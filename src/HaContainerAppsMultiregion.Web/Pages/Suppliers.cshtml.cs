using HaContainerAppsMultiregion.Web.Data;
using HaContainerAppsMultiregion.Web.Models;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace HaContainerAppsMultiregion.Web.Pages;

public class SuppliersModel(ManufacturingDbContext db) : PageModel
{
    public IList<Supplier> Suppliers { get; set; } = [];

    public async Task OnGetAsync()
    {
        Suppliers = await db.Suppliers
            .Include(s => s.Parts)
            .OrderBy(s => s.Name)
            .ToListAsync();
    }
}
