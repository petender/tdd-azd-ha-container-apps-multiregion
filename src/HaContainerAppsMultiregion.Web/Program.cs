using HaContainerAppsMultiregion.Web.Data;
using Microsoft.EntityFrameworkCore;

var builder = WebApplication.CreateBuilder(args);

// PostgreSQL via EF Core — connection string from env var or appsettings
var connectionString = builder.Configuration.GetConnectionString("PostgreSQL")
    ?? Environment.GetEnvironmentVariable("POSTGRESQL_CONNECTION_STRING")
    ?? "Host=localhost;Database=manufacturing;Username=postgres;Password=postgres";

builder.Services.AddDbContext<ManufacturingDbContext>(options =>
    options.UseNpgsql(connectionString));

// Application Insights telemetry
builder.Services.AddApplicationInsightsTelemetry();

// Health checks — app + PostgreSQL connectivity
builder.Services.AddHealthChecks()
    .AddNpgSql(connectionString, name: "postgresql");

builder.Services.AddRazorPages();

var app = builder.Build();

// Auto-migrate and seed on startup
using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<ManufacturingDbContext>();
    db.Database.EnsureCreated();
}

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
