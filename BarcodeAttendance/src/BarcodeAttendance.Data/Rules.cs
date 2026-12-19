namespace BarcodeAttendance.Data;

public sealed class AttendanceOptions
{
    /// <summary>Lectures may only be started on study days (Sunday–Thursday inside the semester). Off in Development.</summary>
    public bool RequireStudyDay { get; set; } = true;

    /// <summary>How long one QR token stays valid.</summary>
    public int QrLifetimeMinutes { get; set; } = 15;

    /// <summary>Longest delay between scanning and syncing a scan. UNDECIDED by the team (API_HANDOFF.md): confirm it.</summary>
    public int MaxSyncDelayMinutes { get; set; } = 1440;

    public int MaxLocationAccuracyMeters { get; set; } = 50;

    /// <summary>Campus circle. While null, location checks are skipped. UNDECIDED by the team: set the real coordinates.</summary>
    public CampusOptions? Campus { get; set; }
}

public sealed class CampusOptions
{
    public double Latitude { get; set; }
    public double Longitude { get; set; }
    public double RadiusMeters { get; set; } = 500;
}

/// <summary>UTC helpers. The Flutter client works with whole seconds, so server timestamps are truncated.</summary>
public static class TimeHelper
{
    public static DateTime NowUtc() => Truncate(DateTime.UtcNow);

    public static DateTime Truncate(DateTime value) =>
        new(value.Ticks - value.Ticks % TimeSpan.TicksPerSecond, DateTimeKind.Utc);

    /// <summary>Converts a client-supplied instant to UTC.</summary>
    public static DateTime AsUtc(DateTime value) =>
        value.Kind == DateTimeKind.Utc ? value : value.ToUniversalTime();
}

public static class PlanCalendar
{
    /// <summary>Teaching week (1-based) at the given instant, or null outside study days / the semester.</summary>
    public static int? TeachingWeekAt(SemesterPlan plan, DateTime utcNow)
    {
        var local = utcNow.AddMinutes(plan.CampusUtcOffsetMinutes);
        var elapsedDays = DateOnly.FromDateTime(local).DayNumber - plan.FirstSunday.DayNumber;
        if (elapsedDays < 0 || elapsedDays % 7 >= 5) return null; // Sunday..Thursday only
        var week = elapsedDays / 7 + 1;
        return week <= plan.WeeksCount ? week : null;
    }

    /// <summary>Week shown as "current" in the web portal: the calendar week, kept inside 1..WeeksCount.</summary>
    public static int CurrentWeek(SemesterPlan plan, DateTime utcNow)
    {
        var local = utcNow.AddMinutes(plan.CampusUtcOffsetMinutes);
        var elapsedDays = DateOnly.FromDateTime(local).DayNumber - plan.FirstSunday.DayNumber;
        var week = elapsedDays < 0 ? 1 : elapsedDays / 7 + 1;
        return Math.Clamp(week, 1, Math.Max(1, plan.WeeksCount));
    }

    /// <summary>The Flutter client expects the first Sunday as midnight UTC.</summary>
    public static DateTime FirstSundayUtc(SemesterPlan plan) =>
        new(plan.FirstSunday.Year, plan.FirstSunday.Month, plan.FirstSunday.Day, 0, 0, 0, DateTimeKind.Utc);
}

public static class GeoMath
{
    public static double DistanceMeters(double lat1, double lon1, double lat2, double lon2)
    {
        const double earthRadius = 6_371_000;
        static double Rad(double d) => d * Math.PI / 180;
        var dLat = Rad(lat2 - lat1);
        var dLon = Rad(lon2 - lon1);
        var a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2) +
                Math.Cos(Rad(lat1)) * Math.Cos(Rad(lat2)) * Math.Sin(dLon / 2) * Math.Sin(dLon / 2);
        return 2 * earthRadius * Math.Atan2(Math.Sqrt(a), Math.Sqrt(1 - a));
    }
}
