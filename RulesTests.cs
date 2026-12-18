using BarcodeAttendance.Data;

namespace BarcodeAttendance.Tests.Unit;

public class PlanCalendarTests
{
    // 4 January 2026 is a Sunday.
    private static readonly DateOnly FirstSunday = new(2026, 1, 4);

    private static SemesterPlan Plan(int weeks = 14, int offsetMinutes = 0) =>
        new() { FirstSunday = FirstSunday, WeeksCount = weeks, CampusUtcOffsetMinutes = offsetMinutes };

    private static DateTime Utc(int year, int month, int day, int hour = 9) => new(year, month, day, hour, 0, 0, DateTimeKind.Utc);

    [Fact]
    public void Test_data_starts_on_a_sunday() => Assert.Equal(DayOfWeek.Sunday, FirstSunday.DayOfWeek);

    [Theory]
    [InlineData(2026, 1, 4, 1)]   // Sunday of week 1
    [InlineData(2026, 1, 8, 1)]   // Thursday of week 1
    [InlineData(2026, 1, 11, 2)]  // Sunday of week 2
    [InlineData(2026, 1, 15, 2)]  // Thursday of week 2
    [InlineData(2026, 4, 5, 14)]  // Sunday of the last week
    public void Study_days_inside_the_semester_belong_to_their_week(int y, int m, int d, int expectedWeek) =>
        Assert.Equal(expectedWeek, PlanCalendar.TeachingWeekAt(Plan(), Utc(y, m, d)));

    [Theory]
    [InlineData(2026, 1, 9)]   // Friday
    [InlineData(2026, 1, 10)]  // Saturday
    [InlineData(2026, 1, 3)]   // the day before the semester
    [InlineData(2026, 4, 12)]  // Sunday after the last week
    public void Weekends_and_days_outside_the_semester_are_not_teaching_days(int y, int m, int d) =>
        Assert.Null(PlanCalendar.TeachingWeekAt(Plan(), Utc(y, m, d)));

    [Fact]
    public void Campus_time_zone_moves_the_day_boundary()
    {
        var saturdayNightUtc = Utc(2026, 1, 10, 22);            // Saturday 22:00 UTC
        Assert.Null(PlanCalendar.TeachingWeekAt(Plan(offsetMinutes: 0), saturdayNightUtc));
        Assert.Equal(2, PlanCalendar.TeachingWeekAt(Plan(offsetMinutes: 180), saturdayNightUtc)); // already Sunday 01:00 on campus
    }

    [Fact]
    public void Current_week_is_clamped_to_the_semester()
    {
        Assert.Equal(1, PlanCalendar.CurrentWeek(Plan(), Utc(2025, 12, 1)));
        Assert.Equal(3, PlanCalendar.CurrentWeek(Plan(), Utc(2026, 1, 20)));
        Assert.Equal(14, PlanCalendar.CurrentWeek(Plan(), Utc(2027, 1, 1)));
        Assert.Equal(5, PlanCalendar.CurrentWeek(Plan(weeks: 5), Utc(2027, 1, 1)));
    }

    [Fact]
    public void First_sunday_is_sent_as_midnight_utc()
    {
        var value = PlanCalendar.FirstSundayUtc(Plan());
        Assert.Equal(DateTimeKind.Utc, value.Kind);
        Assert.Equal(new DateTime(2026, 1, 4, 0, 0, 0), value);
    }
}

public class GeoMathTests
{
    [Fact]
    public void Same_point_is_zero_metres() => Assert.Equal(0, GeoMath.DistanceMeters(33.5, 36.3, 33.5, 36.3), 3);

    [Fact]
    public void One_degree_of_latitude_is_about_111_km()
    {
        var metres = GeoMath.DistanceMeters(33.0, 36.0, 34.0, 36.0);
        Assert.InRange(metres, 110_500, 111_900);
    }

    [Fact]
    public void Distance_is_symmetric_and_small_distances_are_precise()
    {
        var a = GeoMath.DistanceMeters(33.5000, 36.3000, 33.5009, 36.3000); // ≈ 100 m north
        var b = GeoMath.DistanceMeters(33.5009, 36.3000, 33.5000, 36.3000);
        Assert.Equal(a, b, 6);
        Assert.InRange(a, 98, 102);
    }
}

public class TimeHelperTests
{
    [Fact]
    public void Truncate_drops_fractions_and_keeps_utc()
    {
        var value = new DateTime(2026, 5, 1, 10, 30, 45, DateTimeKind.Utc).AddTicks(1234567);
        var truncated = TimeHelper.Truncate(value);
        Assert.Equal(new DateTime(2026, 5, 1, 10, 30, 45), truncated);
        Assert.Equal(DateTimeKind.Utc, truncated.Kind);
    }

    [Fact]
    public void Now_has_no_sub_second_part()
    {
        var now = TimeHelper.NowUtc();
        Assert.Equal(0, now.Ticks % TimeSpan.TicksPerSecond);
        Assert.Equal(DateTimeKind.Utc, now.Kind);
    }

    [Fact]
    public void AsUtc_keeps_utc_and_converts_local_to_the_same_instant()
    {
        var utc = new DateTime(2026, 5, 1, 10, 0, 0, DateTimeKind.Utc);
        Assert.Equal(utc, TimeHelper.AsUtc(utc));

        var local = utc.ToLocalTime();
        var converted = TimeHelper.AsUtc(local);
        Assert.Equal(DateTimeKind.Utc, converted.Kind);
        Assert.Equal(utc, converted);
    }
}
