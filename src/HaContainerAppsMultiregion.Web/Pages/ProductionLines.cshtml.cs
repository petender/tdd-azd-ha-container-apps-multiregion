using HaContainerAppsMultiregion.Web.Data;
using HaContainerAppsMultiregion.Web.Models;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace HaContainerAppsMultiregion.Web.Pages;

public class ProductionLinesModel(ManufacturingDbContext db) : PageModel
{
    public IList<ProductionLine> Lines { get; set; } = [];

    public async Task OnGetAsync()
    {
        Lines = await db.ProductionLines
            .Include(p => p.Vehicles)
            .OrderBy(p => p.Name)
            .ToListAsync();
    }
}
