import '../daos/customers_dao.dart';
import '../db/database.dart';
import 'settings_repository.dart';

class CustomerRepository {
  CustomerRepository(this._dao, this._settings);
  final CustomersDao _dao;
  final SettingsRepository _settings;

  Stream<List<CustomerListItem>> watchList(CustomerFilter filter,
          {String? today}) =>
      _dao.watchList(filter, today: today);

  Stream<List<CustomerListItem>> watchByFollowUp(
          {String? from, String? to, int? limit}) =>
      _dao.watchByFollowUp(from: from, to: to, limit: limit);

  Stream<DashboardCounts> watchDashboard({
    required String today,
    required String weekEnd,
    required String periodFrom,
    required String periodTo,
  }) =>
      _dao.watchDashboard(
          today: today,
          weekEnd: weekEnd,
          periodFrom: periodFrom,
          periodTo: periodTo);

  Stream<List<NamedCount>> watchCountsByCategory() =>
      _dao.watchCountsByLookup('category_id');
  Stream<List<NamedCount>> watchCountsBySource() =>
      _dao.watchCountsByLookup('source_id');
  Stream<List<NamedCount>> watchTopCities() => _dao.watchTopCities();

  Stream<List<String>> watchCities() => _dao.watchCities();

  Future<Customer?> getById(String id) => _dao.getById(id);

  Future<Customer?> findDuplicatePhone(String phone, {String? excludeId}) =>
      _dao.findByPhone(phone, excludeId: excludeId);

  /// Another customer using any of [phones] (phone, 2nd phone, WhatsApp).
  Future<Customer?> findDuplicateAnyPhone(Iterable<String> phones,
          {String? excludeId}) =>
      _dao.findByAnyPhone(phones, excludeId: excludeId);

  Stream<ClassificationCounts> watchClassificationCounts() =>
      _dao.watchClassificationCounts();

  /// The list as shown (search, filters, sort), once (Excel export).
  Future<List<CustomerListItem>> list(CustomerFilter filter, {String? today}) =>
      _dao.watchList(filter, today: today).first;

  /// Creates a customer; the code (C-0001 …) comes from the code settings.
  Future<Customer> create(CustomerDraft draft) async {
    final settings = await _settings.get();
    return _dao.insert(draft, settings.codes);
  }

  /// Adds customers from an Excel file (all or nothing).
  Future<CustomerImportOutcome> importAll({
    required List<CustomerImportItem> newCustomers,
    required List<NewLookup> newLookups,
    required List<(String, CustomerDraft)> fill,
  }) async {
    final settings = await _settings.get();
    return _dao.importAll(
      newCustomers: newCustomers,
      newLookups: newLookups,
      fill: fill,
      codes: settings.codes,
    );
  }

  Future<void> undoImport(CustomerImportOutcome outcome) =>
      _dao.undoImport(outcome);

  Future<void> update(String id, CustomerDraft draft) => _dao.update(id, draft);
  Future<void> delete(String id) => _dao.softDelete(id);
  Future<void> restore(String id) => _dao.restore(id);
}
