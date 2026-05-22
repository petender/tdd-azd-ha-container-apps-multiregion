namespace HaContainerAppsMultiregion.Web.Models;

public class Supplier
{
    public int Id { get; set; }
    public string Name { get; set; } = string.Empty;
    public string Country { get; set; } = string.Empty;
    public int LeadTimeDays { get; set; }
    public decimal Rating { get; set; }

    public ICollection<Part> Parts { get; set; } = [];
}
