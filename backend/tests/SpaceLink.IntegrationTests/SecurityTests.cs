using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using Shouldly;

namespace SpaceLink.IntegrationTests;

[Collection(ApiCollection.Name)]
public class SecurityTests(ApiFixture api)
{
    [Fact]
    public async Task Account_endpoints_require_a_token()
    {
        var anonymous = api.CreateClient();
        (await anonymous.GetAsync("/api/v1/me")).StatusCode.ShouldBe(HttpStatusCode.Unauthorized);
        (await anonymous.GetAsync("/api/v1/admin/dashboard/summary")).StatusCode.ShouldBe(HttpStatusCode.Unauthorized);
    }

    [Fact]
    public async Task Health_answers_get_and_head()
    {
        // Uptime monitors such as UptimeRobot check with HEAD by default.
        var client = api.CreateClient();
        Assert.Equal(HttpStatusCode.OK, (await client.GetAsync("/health")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await client.SendAsync(new HttpRequestMessage(HttpMethod.Head, "/health"))).StatusCode);
    }

    [Fact]
    public async Task Forged_token_is_rejected()
    {
        var client = api.CreateClient();
        client.DefaultRequestHeaders.Authorization = new("Bearer", "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.invalid");
        (await client.GetAsync("/api/v1/me")).StatusCode.ShouldBe(HttpStatusCode.Unauthorized);
    }

    [Fact]
    public async Task Admin_endpoints_require_permission()
    {
        var user = await api.CreateUserAsync("plain");
        var me = await user.Http.GetFromJsonAsync<JsonElement>("/api/v1/me");
        me.GetProperty("permissions").GetArrayLength().ShouldBe(0);
        (await user.Http.GetAsync("/api/v1/admin/dashboard/summary")).StatusCode.ShouldBe(HttpStatusCode.Forbidden);
        (await user.Http.GetAsync("/api/v1/admin/app-versions")).StatusCode.ShouldBe(HttpStatusCode.Forbidden);

        await api.GrantRoleAsync(user.Id, "admin");
        (await user.Http.GetAsync("/api/v1/admin/dashboard/summary")).StatusCode.ShouldBe(HttpStatusCode.OK);
        // admin role does not include roles.manage
        (await user.Http.GetAsync("/api/v1/admin/roles")).StatusCode.ShouldBe(HttpStatusCode.Forbidden);
    }

    [Fact]
    public async Task Deactivated_admin_is_blocked_and_audited()
    {
        var admin = await api.CreateUserAsync("admin");
        await api.GrantRoleAsync(admin.Id, "superadmin");
        var target = await api.CreateUserAsync("target");

        var response = await admin.Http.PatchAsJsonAsync($"/api/v1/admin/users/{target.Id}/status", new { isActive = false, reason = "test" });
        response.StatusCode.ShouldBe(HttpStatusCode.OK);

        var blocked = await target.Http.GetAsync("/api/v1/me");
        blocked.StatusCode.ShouldBe(HttpStatusCode.Forbidden);
        (await blocked.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("code").GetString().ShouldBe("account_disabled");

        var logs = await admin.Http.GetFromJsonAsync<JsonElement>("/api/v1/admin/audit-logs?action=user.deactivated");
        logs.GetProperty("items").EnumerateArray().ShouldContain(l => l.GetProperty("entityId").GetString() == target.Id.ToString());

        (await admin.Http.PatchAsJsonAsync($"/api/v1/admin/users/{admin.Id}/status", new { isActive = false }))
            .StatusCode.ShouldBe(HttpStatusCode.UnprocessableEntity);
    }

    [Fact]
    public async Task A_published_release_is_offered_counted_and_redirected()
    {
        var admin = await api.CreateUserAsync("releaser");
        await api.GrantRoleAsync(admin.Id, "admin");
        var build = Random.Shared.Next(1_000, 1_000_000);
        const string url = "https://example.com/SpaceLinkHost-Setup.exe";

        var created = await admin.Http.PostAsJsonAsync("/api/v1/admin/app-versions", new
        {
            platform = "windows", version = "9.9.9", buildNumber = build, minSupportedBuild = 1,
            downloadUrl = url, releaseNotes = "Test release", isPublished = true,
        });
        created.StatusCode.ShouldBe(HttpStatusCode.Created);
        var id = (await created.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetString();

        var anonymous = api.CreateClient(new WebApplicationFactoryClientOptions { AllowAutoRedirect = false });
        var site = await anonymous.GetFromJsonAsync<JsonElement>("/api/v1/public/site-config");
        site.GetProperty("releases").EnumerateArray().ShouldContain(r => r.GetProperty("id").GetString() == id);

        var before = await DownloadsOf(admin, id!);
        var download = await anonymous.GetAsync("/api/v1/public/download/windows");
        download.StatusCode.ShouldBe(HttpStatusCode.Redirect);
        download.Headers.Location!.ToString().ShouldBe(url);
        (await DownloadsOf(admin, id!)).ShouldBe(before + 1);

        (await anonymous.GetAsync("/api/v1/public/download/ios")).StatusCode.ShouldBe(HttpStatusCode.NotFound);

        (await admin.Http.DeleteAsync($"/api/v1/admin/app-versions/{id}")).StatusCode.ShouldBe(HttpStatusCode.NoContent);
    }

    [Fact]
    public async Task Validation_errors_are_problem_details_with_fields()
    {
        var admin = await api.CreateUserAsync("validator");
        await api.GrantRoleAsync(admin.Id, "admin");
        var response = await admin.Http.PostAsJsonAsync("/api/v1/admin/app-versions", new
        {
            platform = "ios", version = "one", buildNumber = 1, minSupportedBuild = 1, isPublished = false,
        });
        response.StatusCode.ShouldBe(HttpStatusCode.BadRequest);
        var problem = await response.Content.ReadFromJsonAsync<JsonElement>();
        problem.GetProperty("errors").TryGetProperty("platform", out _).ShouldBeTrue();
    }

    private static async Task<long> DownloadsOf(TestUser admin, string versionId)
    {
        var rows = await admin.Http.GetFromJsonAsync<JsonElement>("/api/v1/admin/dashboard/version-downloads");
        return rows.EnumerateArray().First(r => r.GetProperty("versionId").GetString() == versionId).GetProperty("downloads").GetInt64();
    }
}
