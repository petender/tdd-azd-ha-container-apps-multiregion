using HaContainerAppsMultiregion.Web.Data;
using HaContainerAppsMultiregion.Web.Models;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace HaContainerAppsMultiregion.Web.Pages;

public class PartsModel(ManufacturingDbContext db) : PageModel
{
    public IList<Part> Parts { get; set; } = [];

    public async Task OnGetAsync()
    {
        Parts = await db.Parts
            .Include(p => p.Supplier)
            .OrderBy(p => p.Category)
            .ThenBy(p => p.Name)
            .ToListAsync();
    }
}
