<?php

namespace Tests\Feature;

use App\Services\Prayer\MosqueScheduleImporter;
use Illuminate\Contracts\Console\Kernel;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Bootstrap\LoadConfiguration;
use InvalidArgumentException;
use Tests\TestCase;

class MosqueScheduleImportTest extends TestCase
{
    private const ID = 'test-import-mosque';

    public function createApplication(): Application
    {
        $app = require __DIR__.'/../../bootstrap/app.php';
        $app->afterBootstrapping(LoadConfiguration::class, function ($app) {
            $app['config']->set(['database.default' => 'sqlite', 'database.connections.sqlite.database' => ':memory:',
                'cache.default' => 'array', 'logging.default' => 'null']);
        });
        $app->make(Kernel::class)->bootstrap();

        return $app;
    }

    protected function tearDown(): void
    {
        @unlink(storage_path('app/prayer/schedules/'.self::ID.'.json'));
        parent::tearDown();
    }

    private function csv(string $body): string
    {
        $path = tempnam(sys_get_temp_dir(), 'sched');
        file_put_contents($path, $body);

        return $path;
    }

    public function test_csv_is_converted_published_and_served_to_the_tv(): void
    {
        $importer = new MosqueScheduleImporter;
        $rows = $importer->readRows($this->csv(
            "\xEF\xBB\xBFdate;fajr;sunrise;dhuhr;asr;maghrib;isha;iqama_fajr\n".
            "2027-03-28;04:51;06:47;13:21;16:51;19:52;21:36;05:20\n".
            "2027-03-27;03:53;05:49;12:21:00;15:50;18:50;0.85\n"
        ), 'csv');
        $schedule = $importer->convert($rows, self::ID, ' Fredericia ', 'Europe/Copenhagen');

        $this->assertSame(['2027-03-27', '2027-03-28'], array_keys($schedule['timetable']));
        $this->assertSame(['03:53', '05:49', '12:21', '15:50', '18:50', '20:24'], $schedule['timetable']['2027-03-27']);
        $this->assertSame('Fredericia', $schedule['city']);
        $this->assertEquals((object) ['2027-03-28' => ['fajr' => '05:20']], $schedule['dailyIqama']);

        $importer->publish($schedule);
        $response = $this->get('/api/salahaldin/v1/schedules/'.self::ID)->assertOk();
        $served = json_decode(file_get_contents($response->baseResponse->getFile()->getPathname()), true);
        $this->assertSame(1, $served['schemaVersion']);
        $this->assertSame('Europe/Copenhagen', $served['timezone']);
        $this->assertSame('21:36', $served['timetable']['2027-03-28'][5]);
    }

    public function test_invalid_input_is_rejected_with_the_row_number(): void
    {
        $importer = new MosqueScheduleImporter;
        $header = "date,fajr,sunrise,dhuhr,asr,maghrib,isha\n";
        $cases = [
            [$header."2027-01-01,5:5,08:00,12:00,13:30,15:50,17:40\n", 'Row 2: Expected HH:MM'],
            [$header."2027-02-30,05:05,08:00,12:00,13:30,15:50,17:40\n", 'Row 2: Invalid ISO date'],
            [$header."2027-01-01,05:05,08:00,12:00,13:30,15:50,17:40\n2027-01-01,05:05,08:00,12:00,13:30,15:50,17:40\n", 'Row 3: Duplicate'],
            ["date,fajr,dhuhr\n2027-01-01,05:05,12:00\n", 'Missing required headers'],
        ];
        foreach ($cases as [$body, $message]) {
            try {
                $importer->convert($importer->readRows($this->csv($body), 'csv'), self::ID, 'City', 'Europe/Copenhagen');
                $this->fail("Accepted invalid input: {$message}");
            } catch (InvalidArgumentException $e) {
                $this->assertStringContainsString($message, $e->getMessage());
            }
        }
        $rows = $importer->readRows($this->csv($header."2027-01-01,05:05,08:00,12:00,13:30,15:50,17:40\n"), 'csv');
        foreach ([['Bad_ID', 'Europe/Copenhagen'], [self::ID, 'CET+1'], [self::ID, 'Mars/Olympus']] as [$id, $zone]) {
            try {
                $importer->convert($rows, $id, 'City', $zone);
                $this->fail("Accepted {$id} {$zone}");
            } catch (InvalidArgumentException) {
                $this->addToAssertionCount(1);
            }
        }
        $this->expectExceptionMessage('Full-year mode');
        $importer->convert($rows, self::ID, 'City', 'Europe/Copenhagen', true);
    }

    public function test_publishing_requires_the_prayer_import_permission(): void
    {
        $route = app('router')->getRoutes()->getByName('mosque-schedules.import');
        $this->assertNotNull($route);
        $this->assertContains('admin', $route->gatherMiddleware());
        $this->assertContains('can:import_prayer_times', $route->gatherMiddleware());
        $status = $this->post(route('mosque-schedules.import'))->getStatusCode();
        $this->assertTrue($status >= 300, "Unauthenticated upload returned {$status}");
        $this->assertFileDoesNotExist(storage_path('app/prayer/schedules/'.self::ID.'.json'));
    }
}
