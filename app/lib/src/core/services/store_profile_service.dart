import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'auth_service.dart';
import 'data_repository.dart';

/// Single source of truth for the store's identity (business name, owner name,
/// contact phone, address, GSTIN) across the app, receipts, PDFs, and exports.
class StoreProfileService extends ChangeNotifier {
  static final StoreProfileService _instance = StoreProfileService._internal();
  factory StoreProfileService() => _instance;
  StoreProfileService._internal();

  static const Set<String> _placeholderNames = {
    'smart counter',
    'smart store',
    'popular collection',
    '',
  };
  static const Set<String> _placeholderPhones = {
    '+91 9876543210',
    '9876543210',
    '',
  };
  static const Set<String> _placeholderAddresses = {
    'main road, sample city',
    'main retail market, city center',
    'main road, city center',
    '',
  };
  static const String _placeholderGstin = '27AAAAA0000A1Z5';

  String _storeName = '';
  String _ownerName = '';
  String _storePhone = '';
  String _storeAddress = '';
  String _storeGstin = '';
  bool _isSetupCompleted = false;
  bool _initialized = false;
  bool _hasCompletedRemoteSync = false;
  Future<void>? _inFlightSync;
  String? _inFlightUserId;
  String? _lastSyncedUserId;

  String get storeName => _storeName;
  String get ownerName => _ownerName;
  String get storePhone => _storePhone;
  String get storeAddress => _storeAddress;
  String get storeGstin => _storeGstin;
  bool get isSetupCompleted => _isSetupCompleted;
  bool get isInitialized => _initialized;

  /// Friendly non-empty label for UI headers, app title, and export subjects.
  String get displayName =>
      _storeName.trim().isNotEmpty ? _storeName.trim() : 'Smart Counter';

  bool isCheckingOnboardingFor(User? user) {
    if (user == null || !user.isOwner || _isSetupCompleted) return false;
    return !(_hasCompletedRemoteSync && _lastSyncedUserId == user.id);
  }

  void ensureRemoteSyncedFor(User? user) {
    if (user == null || !user.isOwner || _isSetupCompleted) return;
    if (_hasCompletedRemoteSync && _lastSyncedUserId == user.id) return;
    if (_inFlightSync != null && _inFlightUserId == user.id) return;
    unawaited(refreshFromRemote(userId: user.id));
  }

  bool needsOnboardingFor(User? user) {
    if (user == null || !user.isOwner) return false;
    return !_isSetupCompleted;
  }

  static bool isPlaceholderName(String value) =>
      _placeholderNames.contains(value.trim().toLowerCase());

  static bool isPlaceholderPhone(String value) =>
      _placeholderPhones.contains(value.trim());

  static bool isPlaceholderAddress(String value) =>
      _placeholderAddresses.contains(value.trim().toLowerCase());

  static bool isPlaceholderGstin(String value) =>
      value.trim().toUpperCase() == _placeholderGstin;

  bool _computeSetupCompleted({
    required String name,
    required String owner,
    required String phone,
    required String address,
    required bool explicitFlag,
  }) {
    // Once explicitly saved via Store Setup, never prompt again.
    if (explicitFlag) return true;

    final hasValidName = !isPlaceholderName(name);
    final hasValidPhone = !isPlaceholderPhone(phone);
    final hasValidAddress = !isPlaceholderAddress(address);

    // Also treat already-populated non-placeholder records as completed
    // (covers databases before the is_setup_completed/owner_name migration).
    return hasValidName && hasValidPhone && hasValidAddress;
  }

  Future<void> init({bool syncRemote = true}) async {
    final prefs = await SharedPreferences.getInstance();
    _storeName = prefs.getString('store_name') ?? '';
    _ownerName = prefs.getString('owner_name') ?? '';
    _storePhone = prefs.getString('store_phone') ?? '';
    _storeAddress = prefs.getString('store_address') ?? '';
    _storeGstin = prefs.getString('store_gstin') ?? '';
    final explicitFlag = prefs.getBool('store_setup_completed') ?? false;

    _isSetupCompleted = _isSetupCompleted ||
        _computeSetupCompleted(
          name: _storeName,
          owner: _ownerName,
          phone: _storePhone,
          address: _storeAddress,
          explicitFlag: explicitFlag,
        );
    _initialized = true;
    notifyListeners();

    if (syncRemote) {
      unawaited(refreshFromRemote(prefs: prefs));
    }
  }

  Future<void> refreshFromRemote({
    SharedPreferences? prefs,
    String? userId,
  }) {
    final existing = _inFlightSync;
    if (existing != null) {
      if (userId == null || _inFlightUserId == userId) {
        return existing;
      }
      // An unauthenticated pre-login sync is in flight; chain an authenticated
      // sync right after so RLS-protected store_settings are read accurately.
      final chained = existing.catchError((_) {}).then(
        (_) => _performRemoteRefresh(prefs: prefs, userId: userId),
      );
      _inFlightSync = chained;
      _inFlightUserId = userId;
      chained.whenComplete(() {
        if (identical(_inFlightSync, chained)) {
          _inFlightSync = null;
          _inFlightUserId = null;
        }
      });
      return chained;
    }

    final future = _performRemoteRefresh(prefs: prefs, userId: userId);
    _inFlightSync = future;
    _inFlightUserId = userId;
    future.whenComplete(() {
      if (identical(_inFlightSync, future)) {
        _inFlightSync = null;
        _inFlightUserId = null;
      }
    });
    return future;
  }

  Future<void> _performRemoteRefresh({
    SharedPreferences? prefs,
    String? userId,
  }) async {
    var shouldNotify = false;
    try {
      final remote = await ApiService().getStoreSettings();
      if (remote != null) {
        final resolvedPrefs = prefs ?? await SharedPreferences.getInstance();
        final nextName = (remote['store_name'] ?? _storeName).toString().trim();
        final nextOwner = (remote['owner_name'] ?? _ownerName).toString().trim();
        final nextPhone =
            (remote['store_phone'] ?? _storePhone).toString().trim();
        final nextAddress =
            (remote['store_address'] ?? _storeAddress).toString().trim();
        final nextGstin =
            (remote['store_gstin'] ?? _storeGstin).toString().trim();
        final remoteFlag = remote['is_setup_completed'] == true ||
            remote['is_setup_completed']?.toString().toLowerCase() == 'true';
        final localFlag = resolvedPrefs.getBool('store_setup_completed') ?? false;

        // Never downgrade a completed setup back to incomplete.
        final nextCompleted = _isSetupCompleted ||
            _computeSetupCompleted(
              name: nextName,
              owner: nextOwner,
              phone: nextPhone,
              address: nextAddress,
              explicitFlag: remoteFlag || localFlag,
            );

        shouldNotify = nextName != _storeName ||
            nextOwner != _ownerName ||
            nextPhone != _storePhone ||
            nextAddress != _storeAddress ||
            nextGstin != _storeGstin ||
            nextCompleted != _isSetupCompleted;

        _storeName = nextName;
        _ownerName = nextOwner;
        _storePhone = nextPhone;
        _storeAddress = nextAddress;
        _storeGstin = nextGstin;
        _isSetupCompleted = nextCompleted;

        if (resolvedPrefs.getString('store_name') != _storeName) {
          await resolvedPrefs.setString('store_name', _storeName);
        }
        if (resolvedPrefs.getString('owner_name') != _ownerName) {
          await resolvedPrefs.setString('owner_name', _ownerName);
        }
        if (resolvedPrefs.getString('store_phone') != _storePhone) {
          await resolvedPrefs.setString('store_phone', _storePhone);
        }
        if (resolvedPrefs.getString('store_address') != _storeAddress) {
          await resolvedPrefs.setString('store_address', _storeAddress);
        }
        if (resolvedPrefs.getString('store_gstin') != _storeGstin) {
          await resolvedPrefs.setString('store_gstin', _storeGstin);
        }
        if (resolvedPrefs.getBool('store_setup_completed') != _isSetupCompleted) {
          await resolvedPrefs.setBool(
            'store_setup_completed',
            _isSetupCompleted,
          );
        }
      }
    } catch (e) {
      debugPrint('[StoreProfileService] refreshFromRemote warning: $e');
    } finally {
      if (userId != null && userId.isNotEmpty) {
        final wasChecked =
            _hasCompletedRemoteSync && _lastSyncedUserId == userId;
        _hasCompletedRemoteSync = true;
        _lastSyncedUserId = userId;
        if (!wasChecked) {
          shouldNotify = true;
        }
      }
      if (shouldNotify) {
        notifyListeners();
      }
    }
  }

  Future<void> saveStoreDetails({
    required String businessName,
    required String ownerName,
    required String phone,
    required String address,
    String gstin = '',
    bool markSetupCompleted = true,
  }) async {
    final cleanName = businessName.trim();
    final cleanOwner = ownerName.trim();
    final cleanPhone = phone.trim();
    final cleanAddress = address.trim();
    final cleanGstin = gstin.trim().toUpperCase();

    _storeName = cleanName;
    _ownerName = cleanOwner;
    _storePhone = cleanPhone;
    _storeAddress = cleanAddress;
    _storeGstin = cleanGstin;
    if (markSetupCompleted) {
      _isSetupCompleted = true;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('store_name', _storeName);
    await prefs.setString('owner_name', _ownerName);
    await prefs.setString('store_phone', _storePhone);
    await prefs.setString('store_address', _storeAddress);
    await prefs.setString('store_gstin', _storeGstin);
    await prefs.setBool('store_setup_completed', _isSetupCompleted);

    final payload = <String, dynamic>{
      'store_name': _storeName,
      'owner_name': _ownerName,
      'store_phone': _storePhone,
      'store_address': _storeAddress,
      'store_gstin': _storeGstin,
      'is_setup_completed': _isSetupCompleted,
    };

    try {
      await ApiService()
          .saveStoreSettings(payload)
          .timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('[StoreProfileService] remote save warning: $e');
    }

    notifyListeners();
    DataRepository().notifySettingsChanged();
  }

  /// Convenience snapshot for invoice receipts, PDFs, and CSV/Excel exports.
  Map<String, dynamic> toMap({String? receiptTagline}) {
    return {
      'store_name': displayName,
      'owner_name': _ownerName,
      'store_phone': _storePhone,
      'store_address': _storeAddress,
      'store_gstin': _storeGstin,
      'receipt_tagline': ?receiptTagline,
    };
  }
}
