namespace HaContainerAppsMultiregion.Web.Models;

public class ProductionLine
{
    public int Id { get; set; }
    public string Name { get; set; } = string.Empty;
    public string Location { get; set; } = string.Empty;
    public string Status { get; set; } = "Active";
    public int Capacity { get; set; }

    public ICollection<Vehicle> Vehicles { get; set; } = [];
}
