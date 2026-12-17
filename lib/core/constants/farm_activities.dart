const List<String> defaultFarmActivities = [
  'Land Preparation',
  'Planting',
  'Watering',
  'Fertilizing',
  'Weeding',
  'Spraying',
  'Plant Care',
  'Pest & Disease Control',
  'Harvesting',
  'Cleaning & Sorting',
  'Packing & Storage',
  'Transport',
  'Selling',
  'Farm Maintenance',
  'Other Work',
];

String activitySubFieldKey(String activityValue) {
  if (activityValue.isEmpty || activityValue == 'Watering') {
    return 'source';
  }
  final slug = activityValue
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
  return 'sub_$slug';
}

List<String> getActivityTypesList(List<Map<String, dynamic>> settingsItems) {
  final seen = <String>{};
  final result = <String>[];
  for (final item in settingsItems) {
    if (item['section'] == 'irrigation_log' && item['fieldKey'] == 'activity_type') {
      final val = (item['value'] ?? '').toString().trim();
      if (val.isNotEmpty && seen.add(val)) {
        result.add(val);
      }
    }
  }
  return result;
}

List<String> getActivitySubOptions(
  List<Map<String, dynamic>> settingsItems,
  String activityValue,
) {
  final fieldKey = activitySubFieldKey(activityValue);
  final result = <String>[];
  final seen = <String>{};
  for (final item in settingsItems) {
    if (item['section'] == 'irrigation_log' && item['fieldKey'] == fieldKey) {
      final val = (item['value'] ?? '').toString().trim();
      if (val.isNotEmpty && seen.add(val)) {
        result.add(val);
      }
    }
  }
  return result;
}
