using FluentValidation;
using Microsoft.Extensions.DependencyInjection;
using SpaceLink.Application.Access;
using SpaceLink.Application.Admin;
using SpaceLink.Application.Common;
using SpaceLink.Application.Me;
using SpaceLink.Application.Public;
using SpaceLink.Application.SystemSettings;

namespace SpaceLink.Application;

public static class DependencyInjection
{
    public static IServiceCollection AddApplication(this IServiceCollection services)
    {
        services.AddValidatorsFromAssembly(typeof(DependencyInjection).Assembly, includeInternalTypes: true);
        services.AddSingleton(TimeProvider.System);
        services.AddScoped<IRequestValidator, RequestValidator>();

        services.AddScoped<IUserAccessService, UserAccessService>();
        services.AddScoped<ISystemSettingsProvider, SystemSettingsProvider>();

        services.AddScoped<IMeService, MeService>();
        services.AddScoped<IPublicService, PublicService>();

        services.AddScoped<IDashboardService, DashboardService>();
        services.AddScoped<IAdminUserService, AdminUserService>();
        services.AddScoped<IRoleService, RoleService>();
        services.AddScoped<ISystemSettingsAdminService, SystemSettingsAdminService>();
        services.AddScoped<IAppVersionService, AppVersionService>();
        services.AddScoped<IAnnouncementService, AnnouncementService>();
        services.AddScoped<IAuditLogService, AuditLogService>();
        services.AddScoped<IContactMessageService, ContactMessageService>();
        return services;
    }
}
