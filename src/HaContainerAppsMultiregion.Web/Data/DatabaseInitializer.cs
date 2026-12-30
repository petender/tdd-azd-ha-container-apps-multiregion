using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace HaContainerAppsMultiregion.Web.Data;

// Creates the demo schema once the primary is reachable. The advisory lock serializes replicas in both regions.
public sealed class DatabaseInitializer(IServiceScopeFactory scopes, ILogger<DatabaseInitializer> logger)
    : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                using var scope = scopes.CreateScope();
                await InitializeAsync(scope.ServiceProvider.GetRequiredService<ManufacturingDbContext>(), stoppingToken);
                return;
            }
            catch (Exception ex) when ((ex is NpgsqlException or TimeoutException) && !stoppingToken.IsCancellationRequested)
            {
                logger.LogWarning(ex, "Database initialization failed; retrying.");
                await Task.Delay(TimeSpan.FromSeconds(15), stoppingToken);
            }
        }
    }

    public static async Task InitializeAsync(ManufacturingDbContext db, CancellationToken cancellationToken = default)
    {
        // Closing the session releases the lock, including after a failure.
        await db.Database.OpenConnectionAsync(cancellationToken);
        try
        {
            await db.Database.ExecuteSqlRawAsync("SELECT pg_advisory_lock(727274)", cancellationToken);
            await db.Database.EnsureCreatedAsync(cancellationToken);
            await db.Database.ExecuteSqlRawAsync("SELECT pg_advisory_unlock(727274)", cancellationToken);
        }
        finally
        {
            await db.Database.CloseConnectionAsync();
        }
    }
}
