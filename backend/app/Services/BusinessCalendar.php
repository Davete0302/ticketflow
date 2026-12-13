<?php

namespace App\Services;

use Carbon\CarbonImmutable as Time;

/** Calendar work uses actual UTC seconds within local-date business windows. */
class BusinessCalendar
{
    public function windows(Time $from, Time $until, array $calendar): \Generator
    {
        $tz = $calendar['timezone'];
        $day = $from->setTimezone($tz)->startOfDay();
        $last = $until->setTimezone($tz)->startOfDay();
        $days = 0;
        while ($day->lessThanOrEqualTo($last)) {
            if (++$days > 3660) {
                throw new \DomainException('SLA calendar exceeds ten years.');
            }
            if ($calendar['always_open'] || in_array($day->dayOfWeekIso, $calendar['weekdays'], true)) {
                $start = $calendar['always_open'] ? $day : Time::parse($day->toDateString().' '.$calendar['start'], $tz);
                $end = $calendar['always_open'] ? $day->addDay() : Time::parse($day->toDateString().' '.$calendar['end'], $tz);
                $a = max($from->getTimestamp(), $start->utc()->getTimestamp());
                $b = min($until->getTimestamp(), $end->utc()->getTimestamp());
                if ($b > $a) {
                    yield [$a, $b];
                }
            }$day = $day->addDay()->startOfDay();
        }
    }

    public function segments(int $start, int $end, array $excluded): \Generator
    {
        usort($excluded, fn ($a, $b) => $a[0] <=> $b[0]);
        $cursor = $start;
        foreach ($excluded as [$a,$b]) {
            if ($b <= $cursor || $a >= $end) {
                continue;
            }if ($a > $cursor) {
                yield [$cursor, min($a, $end)];
            }$cursor = max($cursor, $b);
            if ($cursor >= $end) {
                return;
            }
        }
        if ($cursor < $end) {
            yield [$cursor, $end];
        }
    }

    public function seconds(Time $from, Time $until, array $calendar, array $excluded = []): int
    {
        if ($until->lessThanOrEqualTo($from)) {
            return 0;
        }$sum = 0;
        foreach ($this->windows($from, $until, $calendar) as [$a,$b]) {
            foreach ($this->segments($a, $b, $excluded) as [$x,$y]) {
                $sum += $y - $x;
            }
        }

return $sum;
    }

    public function deadline(Time $from, int $seconds, array $calendar, array $excluded = []): Time
    {
        $until = $from->addYears(10);
        foreach ($this->windows($from, $until, $calendar) as [$a,$b]) {
            foreach ($this->segments($a, $b, $excluded) as [$x,$y]) {
                if ($seconds <= $y - $x) {
                    return Time::createFromTimestampUTC($x + $seconds);
                }$seconds -= $y - $x;
            }
        }throw new \DomainException('SLA target exceeds ten-year calendar horizon.');
    }
}
