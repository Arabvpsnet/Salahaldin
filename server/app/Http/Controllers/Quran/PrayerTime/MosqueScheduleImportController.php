<?php

namespace App\Http\Controllers\Quran\PrayerTime;

use App\Http\Controllers\Controller;
use App\Services\Prayer\MosqueScheduleImporter;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Log;
use InvalidArgumentException;

class MosqueScheduleImportController extends Controller
{
    public function import(Request $request, MosqueScheduleImporter $importer)
    {
        $validated = $request->validate([
            'file' => ['required', 'file', 'mimes:xlsx,csv,txt', 'max:1024'],
            'mosque_id' => ['required', 'string', 'max:64', 'regex:/^[a-z0-9-]+$/'],
            'city' => ['required', 'string', 'max:120'],
            'timezone' => ['required', 'timezone:all'],
            'full_year' => ['sometimes', 'boolean'],
        ]);
        $extension = strtolower($validated['file']->getClientOriginalExtension());
        try {
            $schedule = $importer->convert(
                $importer->readRows($validated['file']->getRealPath(), $extension),
                $validated['mosque_id'], $validated['city'], $validated['timezone'],
                (bool) ($validated['full_year'] ?? false),
            );
            $importer->publish($schedule);
        } catch (InvalidArgumentException $exception) {
            // Validation messages name the row and column only, never file paths.
            return response()->json(['message' => $exception->getMessage()], 422);
        } catch (\Throwable $exception) {
            Log::warning('Mosque schedule import rejected', ['exception_type' => get_class($exception)]);
            return response()->json(['message' => 'Schedule import failed'], 422);
        }

        return response()->json([
            'message' => 'Published '.count($schedule['timetable']).' dates for '.$schedule['city'],
            'url' => url('/api/salahaldin/v1/schedules/'.$schedule['mosqueId']),
        ], 201);
    }
}
