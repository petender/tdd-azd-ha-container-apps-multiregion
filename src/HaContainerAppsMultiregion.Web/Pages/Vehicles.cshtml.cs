using HaContainerAppsMultiregion.Web.Data;
using HaContainerAppsMultiregion.Web.Models;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace HaContainerAppsMultiregion.Web.Pages;

public class VehiclesModel(ManufacturingDbContext db) : PageModel
{
    public IList<Vehicle> Vehicles { get; set; } = [];

    public async Task OnGetAsync()
    {
        Vehicles = await db.Vehicles
            .Include(v => v.ProductionLine)
            .OrderByDescending(v => v.StartDate)
            .ToListAsync();
    }
}
