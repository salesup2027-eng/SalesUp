import '../daos/customers_dao.dart';
import '../db/database.dart';
import 'settings_repository.dart';

class CustomerRepository {
  CustomerRepository(this._dao, this._settings);
  final CustomersDao _dao;
  final SettingsRepository _settings;

  Stream<List<CustomerListItem>> watchList(CustomerFilter filter) =>
      _dao.watchList(filter);

  Stream<List<String>> watchCities() => _dao.watchCities();

  Future<Customer?> getById(String id) => _dao.getById(id);

  Future<Customer?> findDuplicatePhone(String phone, {String? excludeId}) =>
      _dao.findByPhone(phone, excludeId: excludeId);

  /// Creates a customer; the code (C-0001 …) comes from the code settings.
  Future<Customer> create(CustomerDraft draft) async {
    final settings = await _settings.get();
    return _dao.insert(draft, settings.codes);
  }

  Future<void> update(String id, CustomerDraft draft) => _dao.update(id, draft);
  Future<void> delete(String id) => _dao.softDelete(id);
  Future<void> restore(String id) => _dao.restore(id);
}
