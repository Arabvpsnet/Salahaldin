<?php

namespace App\Services\Prayer;

use DateTimeZone;
use InvalidArgumentException;
use Shuchkin\SimpleXLSX;

/**
 * Port of tools/prayer_schedule/import_excel.py: turns an approved mosque
 * calendar into the JSON the TV reads from /api/salahaldin/v1/schedules/{id}.
 * No DST hour is added: rows are local civil times.
 */
class MosqueScheduleImporter
{
    public const PRAYERS = ['fajr', 'sunrise', 'dhuhr', 'asr', 'maghrib', 'isha'];
    public const IQAMA = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];
    private const MAX_ROWS = 400;

    /** @return list<array<string, mixed>> */
    public function readRows(string $path, string $extension): array
    {
        if ($extension === 'csv') {
            $lines = preg_split('/\r\n|\n|\r/', ltrim((string) file_get_contents($path), "\xEF\xBB\xBF"));
            $lines = array_values(array_filter($lines, fn ($line) => trim($line) !== ''));
            $delimiter = collect([',', ';', "\t"])->sortByDesc(fn ($d) => substr_count($lines[0] ?? '', $d))->first();
            $table = array_map(fn ($line) => str_getcsv($line, $delimiter, '"', ''), $lines);
        } elseif ($extension === 'xlsx') {
            $xlsx = SimpleXLSX::parse($path);
            if (! $xlsx) {
                throw new InvalidArgumentException('Invalid spreadsheet');
            }
            $table = array_values(array_filter($xlsx->rows(), fn ($row) => array_filter($row, fn ($c) => $c !== '' && $c !== null)));
        } else {
            throw new InvalidArgumentException('Only .csv or .xlsx input is permitted');
        }
        if (count($table) - 1 > self::MAX_ROWS) {
            throw new InvalidArgumentException('Too many rows');
        }
        $fields = array_map(fn ($c) => strtolower(trim((string) $c)), array_shift($table) ?? []);

        return array_map(fn ($row) => array_combine($fields, array_pad(array_slice($row, 0, count($fields)), count($fields), null)), $table);
    }

    /** @param list<array<string, mixed>> $rows */
    public function convert(array $rows, string $mosqueId, string $city, string $timezone, bool $fullYear = false): array
    {
        if (! preg_match('/^[a-z0-9-]+$/', $mosqueId)) {
            throw new InvalidArgumentException('Mosque ID must use lowercase letters, digits and dashes');
        }
        if (trim($city) === '') {
            throw new InvalidArgumentException('City is required');
        }
        if (! in_array($timezone, DateTimeZone::listIdentifiers(), true)) {
            throw new InvalidArgumentException('Timezone must be an IANA zone such as Europe/Copenhagen');
        }
        if ($rows === []) {
            throw new InvalidArgumentException('At least one date is required');
        }
        $timetable = $dailyIqama = [];
        foreach ($rows as $index => $row) {
            $line = $index + 2;
            foreach (['date', ...self::PRAYERS] as $key) {
                if (! array_key_exists($key, $row)) {
                    throw new InvalidArgumentException('Missing required headers: date, '.implode(', ', self::PRAYERS));
                }
            }
            $day = $this->date($row['date'], $line);
            if (isset($timetable[$day])) {
                throw new InvalidArgumentException("Row {$line}: Duplicate local date");
            }
            $timetable[$day] = array_map(fn ($p) => $this->time($row[$p], $line), self::PRAYERS);
            $overrides = [];
            foreach (self::IQAMA as $prayer) {
                $raw = $row['iqama_'.$prayer] ?? null;
                if ($raw !== null && trim((string) $raw) !== '') {
                    $overrides[$prayer] = $this->time($raw, $line);
                }
            }
            if ($overrides) {
                $dailyIqama[$day] = $overrides;
            }
        }
        ksort($timetable);
        ksort($dailyIqama);
        if ($fullYear) {
            $year = (int) substr(array_key_first($timetable), 0, 4);
            $expected = [];
            for ($d = new \DateTimeImmutable("{$year}-01-01"); (int) $d->format('Y') === $year; $d = $d->modify('+1 day')) {
                $expected[] = $d->format('Y-m-d');
            }
            if (array_keys($timetable) !== $expected) {
                throw new InvalidArgumentException('Full-year mode requires all 365/366 local dates of one calendar year');
            }
        }

        return ['schemaVersion' => 1, 'mosqueId' => $mosqueId, 'city' => trim($city), 'timezone' => $timezone,
            'timetable' => $timetable, 'dailyIqama' => (object) $dailyIqama];
    }

    /** Writes atomically so the TV never reads a half-written file. */
    public function publish(array $schedule): string
    {
        $dir = storage_path('app/prayer/schedules');
        if (! is_dir($dir) && ! mkdir($dir, 0755, true) && ! is_dir($dir)) {
            throw new \RuntimeException('Cannot create schedule directory');
        }
        $target = $dir.'/'.$schedule['mosqueId'].'.json';
        $temp = tempnam($dir, 'schedule');
        file_put_contents($temp, json_encode($schedule, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR)."\n");
        chmod($temp, 0644);
        rename($temp, $target);

        return $target;
    }

    private function date(mixed $value, int $line): string
    {
        $text = trim((string) $value);
        if (preg_match('/^(\d{4})-(\d{2})-(\d{2})(?: 00:00:00)?$/', $text, $m) && checkdate((int) $m[2], (int) $m[3], (int) $m[1])) {
            return "{$m[1]}-{$m[2]}-{$m[3]}";
        }
        throw new InvalidArgumentException("Row {$line}: Invalid ISO date: {$text}");
    }

    private function time(mixed $value, int $line): string
    {
        // Excel can store time as a 0..1 day fraction in non-formatted cells.
        if (is_numeric($value) && (float) $value >= 0 && (float) $value < 1) {
            $minute = (int) round((float) $value * 1440);
            if ($minute < 1440) {
                return sprintf('%02d:%02d', intdiv($minute, 60), $minute % 60);
            }
        }
        $text = trim((string) $value);
        if (preg_match('/^(?:\d{4}-\d{2}-\d{2} )?([01]\d|2[0-3]):([0-5]\d)(?::00)?$/', $text, $m)) {
            return "{$m[1]}:{$m[2]}";
        }
        throw new InvalidArgumentException("Row {$line}: Expected HH:MM, got {$text}");
    }
}
