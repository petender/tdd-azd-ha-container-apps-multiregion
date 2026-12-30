using HaContainerAppsMultiregion.Web.Data;
using HaContainerAppsMultiregion.Web.Health;
using Microsoft.EntityFrameworkCore;

var initializeDb = args.Contains("--initialize-db", StringComparer.Ordinal);
var builder = WebApplication.CreateBuilder(args.Where(arg => arg != "--initialize-db").ToArray());

// PostgreSQL via EF Core — connection string from env var or appsettings
var connectionString = Environment.GetEnvironmentVariable("POSTGRESQL_CONNECTION_STRING")
    ?? builder.Configuration.GetConnectionString("PostgreSQL")
    ?? "Host=localhost;Database=manufacturing;Username=postgres";

var hasConnectionString = Environment.GetEnvironmentVariable("POSTGRESQL_CONNECTION_STRING") is not null
    || builder.Configuration.GetConnectionString("PostgreSQL") is not null;

builder.Services.AddDbContext<ManufacturingDbContext>(options =>
    options.UseNpgsql(connectionString));

// Application Insights telemetry is optional for local and bootstrap runs.
if (!string.IsNullOrWhiteSpace(builder.Configuration["APPLICATIONINSIGHTS_CONNECTION_STRING"]))
    builder.Services.AddApplicationInsightsTelemetry();

// Only route database-backed requests to a writable PostgreSQL primary.
builder.Services.AddHealthChecks()
    .AddCheck<PostgresPrimaryHealthCheck>("postgresql");

builder.Services.AddRazorPages();

if (hasConnectionString && !initializeDb && builder.Configuration.GetValue<bool>("INITIALIZE_DATABASE"))
    builder.Services.AddHostedService<DatabaseInitializer>();

var app = builder.Build();

if (initializeDb)
{
    if (!hasConnectionString)
        throw new InvalidOperationException("Set a PostgreSQL connection string before initializing the database.");

    using var scope = app.Services.CreateScope();
    await DatabaseInitializer.InitializeAsync(scope.ServiceProvider.GetRequiredService<ManufacturingDbContext>());
    return;
}
if (!hasConnectionString)
    app.Logger.LogWarning("No PostgreSQL connection string is configured; readiness will fail.");

// Configure the HTTP request pipeline.
if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Error");
}

app.UseRouting();

app.UseAuthorization();

app.MapStaticAssets();
app.MapRazorPages()
   .WithStaticAssets();

// Health check endpoint for Front Door probes
app.MapHealthChecks("/healthz");

app.Run();
