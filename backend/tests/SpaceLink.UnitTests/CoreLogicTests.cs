using System.Linq.Expressions;
using System.Text.Json;
using SpaceLink.Application.Admin;
using SpaceLink.Application.Common;
using SpaceLink.Domain.Entities;
using Shouldly;

namespace SpaceLink.UnitTests;

public class CoreLogicTests
{
    [Theory]
    [InlineData("version:asc", "version", false)]
    [InlineData("CREATED_AT:desc", "created_at", true)]
    [InlineData(null, "created_at", true)]
    [InlineData("  ", "created_at", true)]
    public void Sort_spec_parses(string? input, string field, bool desc)
    {
        SortSpec.Parse(input, "created_at:desc").ShouldBe((field, desc));
    }

    [Fact]
    public void Unknown_sort_field_falls_back_to_default()
    {
        var data = new[]
        {
            new AppVersion { Version = "0.2.0", CreatedAt = DateTimeOffset.UnixEpoch },
            new AppVersion { Version = "0.1.0", CreatedAt = DateTimeOffset.UtcNow },
        }.AsQueryable();
        var allowed = new Dictionary<string, Expression<Func<AppVersion, object?>>> { ["version"] = v => v.Version, ["created_at"] = v => v.CreatedAt };
        data.ApplySort("password:asc", allowed, "created_at:desc").First().Version.ShouldBe("0.1.0");
        data.ApplySort("version:asc", allowed, "created_at:desc").First().Version.ShouldBe("0.1.0");
    }

    [Fact]
    public void Like_pattern_escapes_wildcards()
    {
        Text.LikePattern("50%_off\\").ShouldBe("%50\\%\\_off\\\\%");
    }

    [Theory]
    [InlineData("maintenance_mode", "true", true)]
    [InlineData("maintenance_mode", "\"yes\"", false)]
    [InlineData("downloads_enabled", "false", true)]
    [InlineData("downloads_enabled", "0", false)]
    [InlineData("support_email", "\"help@example.com\"", true)]
    [InlineData("support_email", "\"nope\"", false)]
    [InlineData("unknown_key", "1", false)]
    public void System_setting_values_are_typed(string key, string json, bool valid)
    {
        using var doc = JsonDocument.Parse(json);
        (SystemSettingsAdminService.ValidateValue(key, doc.RootElement) is null).ShouldBe(valid);
    }
}
