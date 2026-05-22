using HaContainerAppsMultiregion.Web.Data;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace HaContainerAppsMultiregion.Web.Pages;

public class IndexModel(ManufacturingDbContext db, IConfiguration config) : PageModel
{
    public int TotalLines { get; set; }
    public int ActiveLines { get; set; }
    public int CompletedVehicles { get; set; }
    public int InProgressVehicles { get; set; }
    public int QualityHolds { get; set; }
    public string Region { get; set; } = "unknown";
    public string Hostname { get; set; } = "unknown";
    public string DbStatus { get; set; } = "unknown";

    public async Task OnGetAsync()
    {
        TotalLines = await db.ProductionLines.CountAsync();
        ActiveLines = await db.ProductionLines.CountAsync(p => p.Status == "Active");
        CompletedVehicles = await db.Vehicles.CountAsync(v => v.Status == "Completed");
        InProgressVehicles = await db.Vehicles.CountAsync(v => v.Status == "InProgress");
        QualityHolds = await db.Vehicles.CountAsync(v => v.Status == "QualityHold");

        Region = Environment.GetEnvironmentVariable("AZURE_REGION") ?? config["Azure:Region"] ?? "local";
        Hostname = Environment.MachineName;

        try
        {
            await db.Database.CanConnectAsync();
            DbStatus = "Connected (PostgreSQL)";
        }
        catch
        {
            DbStatus = "Unavailable";
        }
    }
}
