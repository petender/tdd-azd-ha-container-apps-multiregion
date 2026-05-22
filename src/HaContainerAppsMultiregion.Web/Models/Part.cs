namespace HaContainerAppsMultiregion.Web.Models;

public class Part
{
    public int Id { get; set; }
    public string PartNumber { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string Category { get; set; } = string.Empty;
    public int SupplierId { get; set; }
    public int QuantityInStock { get; set; }

    public Supplier Supplier { get; set; } = null!;
}
