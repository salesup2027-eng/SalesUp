import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// UUID v4 primary key.
String newId() => _uuid.v4();

/// The id of this installation, written to every row's `device_id` (for
/// future sync). Loaded from the settings table when the database opens.
class DeviceIdHolder {
  DeviceIdHolder._();
  static String value = 'unknown';
}
