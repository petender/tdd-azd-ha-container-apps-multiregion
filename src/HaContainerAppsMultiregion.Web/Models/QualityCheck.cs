namespace HaContainerAppsMultiregion.Web.Models;

public class QualityCheck
{
    public int Id { get; set; }
    public int VehicleId { get; set; }
    public string CheckpointName { get; set; } = string.Empty;
    public string Result { get; set; } = "Pending";
    public string Inspector { get; set; } = string.Empty;
    public DateTime Timestamp { get; set; }

    public Vehicle Vehicle { get; set; } = null!;
}
