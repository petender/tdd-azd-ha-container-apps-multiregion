using HaContainerAppsMultiregion.Web.Data;
using HaContainerAppsMultiregion.Web.Models;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace HaContainerAppsMultiregion.Web.Pages;

public class QualityChecksModel(ManufacturingDbContext db) : PageModel
{
    public IList<QualityCheck> Checks { get; set; } = [];

    public async Task OnGetAsync()
    {
        Checks = await db.QualityChecks
            .Include(q => q.Vehicle)
            .OrderByDescending(q => q.Timestamp)
            .ToListAsync();
    }
}
