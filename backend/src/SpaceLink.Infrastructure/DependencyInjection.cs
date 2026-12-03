using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
using SpaceLink.Application.Common;
using SpaceLink.Infrastructure.Persistence;
using SpaceLink.Infrastructure.Supabase;

namespace SpaceLink.Infrastructure;

public static class DependencyInjection
{
    public static IServiceCollection AddInfrastructure(this IServiceCollection services, IConfiguration configuration)
    {
        // Resolved lazily so configuration added later (tests, hosting overrides) is respected.
        services.AddDbContext<AppDbContext>((sp, o) =>
        {
            var connectionString = sp.GetRequiredService<IConfiguration>().GetConnectionString("Database");
            if (string.IsNullOrWhiteSpace(connectionString))
                throw new InvalidOperationException("ConnectionStrings:Database is not configured.");
            o.UseNpgsql(connectionString, npgsql => npgsql.CommandTimeout(30)).UseSnakeCaseNamingConvention();
        });
        services.AddScoped<IAppDbContext>(sp => sp.GetRequiredService<AppDbContext>());
        services.AddScoped<IUserDataScope, UserDataScope>();
        services.AddScoped<IAuditLogger, AuditLogger>();

        services.AddMemoryCache();

        services.AddOptions<SupabaseOptions>().Bind(configuration.GetSection(SupabaseOptions.Section))
            .Validate(o => Uri.TryCreate(o.Url, UriKind.Absolute, out _), "Supabase:Url must be an absolute URL.")
            .Validate(o => !string.IsNullOrWhiteSpace(o.SecretKey), "Supabase:SecretKey is required.")
            .ValidateOnStart();
        services.AddHttpClient<IAuthAdminClient, SupabaseAuthAdminClient>((sp, c) =>
            SupabaseHttp.Configure(c, sp.GetRequiredService<IOptions<SupabaseOptions>>().Value));
        services.AddHttpClient<IStorageClient, SupabaseStorageClient>((sp, c) =>
        {
            SupabaseHttp.Configure(c, sp.GetRequiredService<IOptions<SupabaseOptions>>().Value);
            c.Timeout = TimeSpan.FromMinutes(10); // APK and setup uploads
        });

        return services;
    }
}
