using FluentValidation.TestHelper;
using SpaceLink.Application.Admin;
using SpaceLink.Application.Public;
using Shouldly;

namespace SpaceLink.UnitTests;

public class ValidationTests
{
    [Theory]
    [InlineData("android")]
    [InlineData("windows")]
    public void Versions_accept_both_platforms(string platform)
    {
        new AppVersionRequestValidator().TestValidate(new AppVersionRequest(platform, "0.2.0", 2, 1, null, "Notes", true))
            .ShouldNotHaveAnyValidationErrors();
    }

    [Theory]
    [InlineData("ios")]
    [InlineData("macos")]
    [InlineData("")]
    public void Versions_reject_other_platforms(string platform)
    {
        new AppVersionRequestValidator().TestValidate(new AppVersionRequest(platform, "0.2.0", 2, 1, null, null, false))
            .ShouldHaveValidationErrorFor(x => x.Platform);
    }

    [Fact]
    public void Versions_need_semver_and_a_sane_minimum_build()
    {
        var result = new AppVersionRequestValidator().TestValidate(new AppVersionRequest("android", "v1", 2, 3, null, null, false));
        result.ShouldHaveValidationErrorFor(x => x.Version);
        result.ShouldHaveValidationErrorFor(x => x.MinSupportedBuild);
    }

    [Fact]
    public void Versions_only_take_https_download_links()
    {
        new AppVersionRequestValidator().TestValidate(new AppVersionRequest("windows", "1.0.0", 1, 1, "http://example.com/a.exe", null, false))
            .ShouldHaveValidationErrorFor(x => x.DownloadUrl);
        // Local Supabase storage during development is plain http on this machine only.
        new AppVersionRequestValidator().TestValidate(new AppVersionRequest("windows", "1.0.0", 1, 1, "http://127.0.0.1:55321/storage/v1/object/public/releases/a.exe", null, false))
            .ShouldNotHaveValidationErrorFor(x => x.DownloadUrl);
        new AppVersionRequestValidator().TestValidate(new AppVersionRequest("windows", "1.0.0", 1, 1, "https://example.com/a.exe", null, false))
            .ShouldNotHaveValidationErrorFor(x => x.DownloadUrl);
    }

    [Fact]
    public void App_config_knows_only_shipped_platforms()
    {
        new AppConfigQueryValidator().TestValidate(new AppConfigQuery("windows", 3)).ShouldNotHaveAnyValidationErrors();
        new AppConfigQueryValidator().TestValidate(new AppConfigQuery("ios", 3)).ShouldHaveValidationErrorFor(x => x.Platform);
    }

    [Fact]
    public void Contact_requires_valid_email_and_message()
    {
        var result = new ContactRequestValidator().TestValidate(new ContactRequest("A", "not-an-email", "Hi", "short", null));
        result.ShouldHaveValidationErrorFor(x => x.Email);
        result.ShouldHaveValidationErrorFor(x => x.Message);
    }

    [Fact]
    public void Download_series_metrics_are_fixed()
    {
        new TimeseriesQueryValidator().TestValidate(new TimeseriesQuery { Metric = "windows_downloads" }).ShouldNotHaveAnyValidationErrors();
        new TimeseriesQueryValidator().TestValidate(new TimeseriesQuery { Metric = "new_users" }).ShouldHaveValidationErrorFor(x => x.Metric);
    }
}
