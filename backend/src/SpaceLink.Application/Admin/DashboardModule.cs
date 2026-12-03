using System.Diagnostics;
using FluentValidation;
using Microsoft.EntityFrameworkCore;
using SpaceLink.Application.Common;
using SpaceLink.Application.SystemSettings;
using SpaceLink.Domain;

namespace SpaceLink.Application.Admin;

public record DashboardSummary(
    long TotalDownloads,
    long DownloadsToday,
    long Downloads30d,
    long AndroidDownloads,
    long WindowsDownloads,
    string? LatestAndroidVersion,
    string? LatestWindowsVersion,
    int PublishedVersions,
    int ActiveAnnouncements,
    int NewContactMessages);

public record TimeseriesPoint(DateTime Bucket, long Value);

/// <summary>Downloads of one release.</summary>
public record VersionDownloadsItem(Guid VersionId, string Platform, string Version, int BuildNumber, bool IsPublished, long Downloads);

public record HealthCheckItem(string Name, string Status, long? LatencyMs, string? Detail);

public record SystemHealth(string Status, IReadOnlyList<HealthCheckItem> Checks, string ApiVersion, DateTimeOffset ServerTime, TimeSpan Uptime, bool MaintenanceMode);

public class TimeseriesQuery
{
    /// <summary><c>downloads</c>, <c>android_downloads</c> or <c>windows_downloads</c>.</summary>
    public string Metric { get; set; } = "downloads";
    public string Granularity { get; set; } = "day";
    public DateTimeOffset? From { get; set; }
    public DateTimeOffset? To { get; set; }
}

public class TimeseriesQueryValidator : AbstractValidator<TimeseriesQuery>
{
    public static readonly IReadOnlyList<string> Metrics = ["downloads", "android_downloads", "windows_downloads"];
    public static readonly IReadOnlyList<string> Granularities = ["day", "month"];

    public TimeseriesQueryValidator()
    {
        RuleFor(x => x.Metric).OneOfRequired(Metrics);
        RuleFor(x => x.Granularity).OneOfRequired(Granularities);
        RuleFor(x => x).Must(x => x.From is null || x.To is null || x.From <= x.To).WithMessage("'from' must be before 'to'.");
    }
}

public interface IDashboardService
{
    Task<DashboardSummary> GetSummaryAsync(CancellationToken ct);
    Task<IReadOnlyList<TimeseriesPoint>> GetTimeseriesAsync(TimeseriesQuery query, CancellationToken ct);
    Task<IReadOnlyList<VersionDownloadsItem>> GetVersionDownloadsAsync(CancellationToken ct);
    Task<SystemHealth> GetSystemHealthAsync(CancellationToken ct);
}

public sealed class DashboardService(
    IAppDbContext db,
    IAuthAdminClient authAdmin,
    ISystemSettingsProvider systemSettings,
    IRequestValidator validator,
    TimeProvider clock) : IDashboardService
{
    // Process start, not first use of this class (static fields initialise lazily).
    private static readonly DateTimeOffset StartedAt = new(Process.GetCurrentProcess().StartTime.ToUniversalTime(), TimeSpan.Zero);

    public async Task<DashboardSummary> GetSummaryAsync(CancellationToken ct)
    {
        var now = clock.GetUtcNow();
        var today = new DateTimeOffset(now.UtcDateTime.Date, TimeSpan.Zero);
        var month = now.AddDays(-30);
        var downloads = db.DownloadEvents.AsNoTracking();

        async Task<string?> Latest(string platform) => await db.AppVersions.AsNoTracking()
            .Where(v => v.Platform == platform && v.IsPublished)
            .OrderByDescending(v => v.BuildNumber)
            .Select(v => v.Version)
            .FirstOrDefaultAsync(ct);

        return new DashboardSummary(
            TotalDownloads: await downloads.LongCountAsync(ct),
            DownloadsToday: await downloads.LongCountAsync(d => d.CreatedAt >= today, ct),
            Downloads30d: await downloads.LongCountAsync(d => d.CreatedAt >= month, ct),
            AndroidDownloads: await downloads.LongCountAsync(d => d.Platform == Platforms.Android, ct),
            WindowsDownloads: await downloads.LongCountAsync(d => d.Platform == Platforms.Windows, ct),
            LatestAndroidVersion: await Latest(Platforms.Android),
            LatestWindowsVersion: await Latest(Platforms.Windows),
            PublishedVersions: await db.AppVersions.CountAsync(v => v.IsPublished, ct),
            ActiveAnnouncements: await db.Announcements.CountAsync(a => a.IsActive && a.StartsAt <= now && (a.EndsAt == null || a.EndsAt > now), ct),
            NewContactMessages: await db.ContactMessages.CountAsync(m => m.Status == ContactStatuses.New, ct));
    }

    public async Task<IReadOnlyList<TimeseriesPoint>> GetTimeseriesAsync(TimeseriesQuery query, CancellationToken ct)
    {
        await validator.ValidateAsync(query, ct);
        var now = clock.GetUtcNow();
        var isDay = query.Granularity == "day";
        var to = (query.To ?? now).UtcDateTime;
        var from = (query.From ?? (isDay ? now.AddDays(-29) : now.AddMonths(-11))).UtcDateTime;

        // Cap the range so a single request cannot generate huge series.
        var maxSpan = isDay ? TimeSpan.FromDays(366) : TimeSpan.FromDays(366 * 5);
        if (to - from > maxSpan) from = to - maxSpan;

        var g = query.Granularity;
        var step = isDay ? "1 day" : "1 month";
        // null = every platform.
        string? platform = query.Metric switch
        {
            "android_downloads" => Platforms.Android,
            "windows_downloads" => Platforms.Windows,
            _ => null,
        };

        FormattableString sql = $"""
            with b as (select generate_series(date_trunc({g}, {from}::timestamp), date_trunc({g}, {to}::timestamp), {step}::interval) as bucket)
            select b.bucket as bucket, count(d.id)::bigint as value
            from b left join app.download_events d
              on date_trunc({g}, d.created_at at time zone 'UTC') = b.bucket and ({platform}::text is null or d.platform = {platform}::text)
            group by b.bucket order by b.bucket
            """;

        return await db.SqlQuery<TimeseriesPoint>(sql).ToListAsync(ct);
    }

    public async Task<IReadOnlyList<VersionDownloadsItem>> GetVersionDownloadsAsync(CancellationToken ct) =>
        await db.AppVersions.AsNoTracking()
            .OrderBy(v => v.Platform).ThenByDescending(v => v.BuildNumber)
            .Select(v => new VersionDownloadsItem(v.Id, v.Platform, v.Version, v.BuildNumber, v.IsPublished,
                db.DownloadEvents.LongCount(d => d.AppVersionId == v.Id)))
            .ToListAsync(ct);

    public async Task<SystemHealth> GetSystemHealthAsync(CancellationToken ct)
    {
        var checks = new List<HealthCheckItem>();

        var sw = Stopwatch.StartNew();
        try
        {
            await db.Roles.AnyAsync(ct);
            checks.Add(new("database", "healthy", sw.ElapsedMilliseconds, null));
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            checks.Add(new("database", "unhealthy", sw.ElapsedMilliseconds, "Database query failed."));
        }

        sw.Restart();
        var authOk = await authAdmin.IsHealthyAsync(ct);
        checks.Add(new("auth", authOk ? "healthy" : "unhealthy", sw.ElapsedMilliseconds, null));

        var settings = await systemSettings.GetAsync(ct);
        var status = checks.Any(c => c.Status == "unhealthy") ? "degraded" : "healthy";
        var version = typeof(DashboardService).Assembly.GetName().Version?.ToString() ?? "1.0.0";
        return new SystemHealth(status, checks, version, clock.GetUtcNow(), DateTimeOffset.UtcNow - StartedAt, settings.MaintenanceMode);
    }
}
