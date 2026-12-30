using HaContainerAppsMultiregion.Web.Models;
using Microsoft.EntityFrameworkCore;

namespace HaContainerAppsMultiregion.Web.Data;

public class ManufacturingDbContext(DbContextOptions<ManufacturingDbContext> options) : DbContext(options)
{
    public DbSet<ProductionLine> ProductionLines => Set<ProductionLine>();
    public DbSet<Vehicle> Vehicles => Set<Vehicle>();
    public DbSet<Part> Parts => Set<Part>();
    public DbSet<QualityCheck> QualityChecks => Set<QualityCheck>();
    public DbSet<Supplier> Suppliers => Set<Supplier>();

    // Demo timestamps are plant-local values without an offset.
    protected override void ConfigureConventions(ModelConfigurationBuilder configurationBuilder) =>
        configurationBuilder.Properties<DateTime>().HaveColumnType("timestamp without time zone");

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.Entity<Vehicle>()
            .HasIndex(v => v.VIN)
            .IsUnique();

        modelBuilder.Entity<Part>()
            .HasIndex(p => p.PartNumber)
            .IsUnique();

        SeedData(modelBuilder);
    }

    private static void SeedData(ModelBuilder modelBuilder)
    {
        modelBuilder.Entity<Supplier>().HasData(
            new Supplier { Id = 1, Name = "Bosch Automotive", Country = "Germany", LeadTimeDays = 14, Rating = 4.8m },
            new Supplier { Id = 2, Name = "Denso Corporation", Country = "Japan", LeadTimeDays = 21, Rating = 4.7m },
            new Supplier { Id = 3, Name = "Continental AG", Country = "Germany", LeadTimeDays = 12, Rating = 4.5m },
            new Supplier { Id = 4, Name = "Aisin Seiki", Country = "Japan", LeadTimeDays = 18, Rating = 4.6m },
            new Supplier { Id = 5, Name = "Magna International", Country = "Canada", LeadTimeDays = 10, Rating = 4.4m },
            new Supplier { Id = 6, Name = "ZF Friedrichshafen", Country = "Germany", LeadTimeDays = 16, Rating = 4.7m }
        );

        modelBuilder.Entity<ProductionLine>().HasData(
            new ProductionLine { Id = 1, Name = "Line A - Sedan Assembly", Location = "Plant 1, East Wing", Status = "Active", Capacity = 120 },
            new ProductionLine { Id = 2, Name = "Line B - SUV Assembly", Location = "Plant 1, West Wing", Status = "Active", Capacity = 80 },
            new ProductionLine { Id = 3, Name = "Line C - Electric Vehicle", Location = "Plant 2, North Wing", Status = "Active", Capacity = 60 },
            new ProductionLine { Id = 4, Name = "Line D - Truck Assembly", Location = "Plant 2, South Wing", Status = "Maintenance", Capacity = 100 }
        );

        modelBuilder.Entity<Vehicle>().HasData(
            new Vehicle { Id = 1, Model = "Apex Sedan X5", VIN = "1HGCM82633A004352", ProductionLineId = 1, Status = "Completed", StartDate = new DateTime(2026, 4, 1), CompletionDate = new DateTime(2026, 4, 3) },
            new Vehicle { Id = 2, Model = "Apex Sedan X5", VIN = "1HGCM82633A004353", ProductionLineId = 1, Status = "InProgress", StartDate = new DateTime(2026, 5, 10), CompletionDate = null },
            new Vehicle { Id = 3, Model = "Trailblazer SUV", VIN = "2T1BU4EE9DC913841", ProductionLineId = 2, Status = "InProgress", StartDate = new DateTime(2026, 5, 12), CompletionDate = null },
            new Vehicle { Id = 4, Model = "Trailblazer SUV", VIN = "2T1BU4EE9DC913842", ProductionLineId = 2, Status = "QualityHold", StartDate = new DateTime(2026, 5, 8), CompletionDate = null },
            new Vehicle { Id = 5, Model = "Volt EV Pro", VIN = "5YJ3E1EA7LF003421", ProductionLineId = 3, Status = "InProgress", StartDate = new DateTime(2026, 5, 14), CompletionDate = null },
            new Vehicle { Id = 6, Model = "Volt EV Pro", VIN = "5YJ3E1EA7LF003422", ProductionLineId = 3, Status = "Completed", StartDate = new DateTime(2026, 4, 20), CompletionDate = new DateTime(2026, 4, 23) },
            new Vehicle { Id = 7, Model = "Apex Sedan X5", VIN = "1HGCM82633A004354", ProductionLineId = 1, Status = "Completed", StartDate = new DateTime(2026, 4, 5), CompletionDate = new DateTime(2026, 4, 7) },
            new Vehicle { Id = 8, Model = "Hauler T900", VIN = "3C6UR5CL2NG112233", ProductionLineId = 4, Status = "Scheduled", StartDate = new DateTime(2026, 5, 20), CompletionDate = null }
        );

        modelBuilder.Entity<Part>().HasData(
            new Part { Id = 1, PartNumber = "ENG-V6-3500", Name = "V6 3.5L Engine Block", Category = "Engine", SupplierId = 1, QuantityInStock = 45 },
            new Part { Id = 2, PartNumber = "TRN-8SPD-01", Name = "8-Speed Automatic Transmission", Category = "Transmission", SupplierId = 4, QuantityInStock = 32 },
            new Part { Id = 3, PartNumber = "CHS-UNI-MK4", Name = "Unibody Chassis Frame MK4", Category = "Chassis", SupplierId = 5, QuantityInStock = 18 },
            new Part { Id = 4, PartNumber = "BRK-DISC-F01", Name = "Front Disc Brake Assembly", Category = "Brakes", SupplierId = 3, QuantityInStock = 120 },
            new Part { Id = 5, PartNumber = "ECU-MAIN-V3", Name = "Main ECU Controller V3", Category = "Electronics", SupplierId = 1, QuantityInStock = 67 },
            new Part { Id = 6, PartNumber = "BAT-EV-75KW", Name = "75kWh Battery Pack", Category = "EV Powertrain", SupplierId = 2, QuantityInStock = 12 },
            new Part { Id = 7, PartNumber = "MOT-ELC-250", Name = "250kW Electric Motor", Category = "EV Powertrain", SupplierId = 2, QuantityInStock = 15 },
            new Part { Id = 8, PartNumber = "SUS-AIR-FR", Name = "Air Suspension Front Kit", Category = "Suspension", SupplierId = 6, QuantityInStock = 28 },
            new Part { Id = 9, PartNumber = "TRN-CVT-EV", Name = "Single-Speed EV Gearbox", Category = "Transmission", SupplierId = 4, QuantityInStock = 22 },
            new Part { Id = 10, PartNumber = "INF-DSPLY-12", Name = "12-inch Infotainment Display", Category = "Electronics", SupplierId = 3, QuantityInStock = 85 }
        );

        modelBuilder.Entity<QualityCheck>().HasData(
            new QualityCheck { Id = 1, VehicleId = 1, CheckpointName = "Paint Inspection", Result = "Pass", Inspector = "Maria Gonzalez", Timestamp = new DateTime(2026, 4, 2, 14, 30, 0) },
            new QualityCheck { Id = 2, VehicleId = 1, CheckpointName = "Alignment Check", Result = "Pass", Inspector = "James Chen", Timestamp = new DateTime(2026, 4, 3, 9, 15, 0) },
            new QualityCheck { Id = 3, VehicleId = 1, CheckpointName = "Final Road Test", Result = "Pass", Inspector = "Robert Kim", Timestamp = new DateTime(2026, 4, 3, 16, 0, 0) },
            new QualityCheck { Id = 4, VehicleId = 4, CheckpointName = "Weld Integrity", Result = "Fail", Inspector = "Sarah Johnson", Timestamp = new DateTime(2026, 5, 9, 11, 45, 0) },
            new QualityCheck { Id = 5, VehicleId = 4, CheckpointName = "Paint Inspection", Result = "Pass", Inspector = "Maria Gonzalez", Timestamp = new DateTime(2026, 5, 9, 8, 30, 0) },
            new QualityCheck { Id = 6, VehicleId = 6, CheckpointName = "Battery Load Test", Result = "Pass", Inspector = "David Park", Timestamp = new DateTime(2026, 4, 22, 10, 0, 0) },
            new QualityCheck { Id = 7, VehicleId = 6, CheckpointName = "Motor Dyno Test", Result = "Pass", Inspector = "David Park", Timestamp = new DateTime(2026, 4, 22, 14, 0, 0) },
            new QualityCheck { Id = 8, VehicleId = 6, CheckpointName = "Final Road Test", Result = "Pass", Inspector = "Robert Kim", Timestamp = new DateTime(2026, 4, 23, 15, 30, 0) }
        );
    }
}
