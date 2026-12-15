class HallModel {
  final String id;
  final String name;
  final int maxCapacity;
  final String invigilatorName;

  const HallModel({
    required this.id,
    required this.name,
    required this.maxCapacity,
    this.invigilatorName = 'Unassigned',
  });
}
