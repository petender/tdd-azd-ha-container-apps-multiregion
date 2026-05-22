namespace HaContainerAppsMultiregion.Web.Models;

public class Vehicle
{
    public int Id { get; set; }
    public string Model { get; set; } = string.Empty;
    public string VIN { get; set; } = string.Empty;
    public int ProductionLineId { get; set; }
    public string Status { get; set; } = "InProgress";
    public DateTime StartDate { get; set; }
    public DateTime? CompletionDate { get; set; }

    public ProductionLine ProductionLine { get; set; } = null!;
    public ICollection<QualityCheck> QualityChecks { get; set; } = [];
}
