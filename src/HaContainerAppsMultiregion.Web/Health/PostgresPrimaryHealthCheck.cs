using HaContainerAppsMultiregion.Web.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Diagnostics.HealthChecks;

namespace HaContainerAppsMultiregion.Web.Health;

public sealed class PostgresPrimaryHealthCheck(ManufacturingDbContext db) : IHealthCheck
{
    public async Task<HealthCheckResult> CheckHealthAsync(
        HealthCheckContext context, CancellationToken cancellationToken = default)
    {
        var writable = await db.Database
            .SqlQueryRaw<bool>("""
                SELECT NOT pg_is_in_recovery()
                    AND current_setting('transaction_read_only') = 'off'
                    AND to_regclass('"ProductionLines"') IS NOT NULL
                    AND to_regclass('"Vehicles"') IS NOT NULL
                    AND to_regclass('"Parts"') IS NOT NULL
                    AND to_regclass('"QualityChecks"') IS NOT NULL
                    AND to_regclass('"Suppliers"') IS NOT NULL AS "Value"
                """)
            .SingleAsync(cancellationToken);

        return writable
            ? HealthCheckResult.Healthy()
            : HealthCheckResult.Unhealthy("PostgreSQL is not a writable, initialized primary.");
    }
}
