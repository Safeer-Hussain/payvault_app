import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/crypto/cold_storage_crypto_service.dart';
import '../../core/platform/biometric_bridge.dart';
import '../../core/utils/app_feedback.dart';
import '../../domain/entities/crypto_asset_entity.dart';
import '../../domain/repositories/cold_storage_repository.dart';
import '../../domain/repositories/vault_repository.dart';

class ColdStorageController extends GetxController {
  final ColdStorageRepository _coldStorageRepository;
  final VaultRepository _vaultRepository;
  final BiometricBridge _biometricBridge;

  ColdStorageController(
    this._coldStorageRepository,
    this._vaultRepository,
    this._biometricBridge,
  );

  final RxList<CryptoAssetEntity> assets = <CryptoAssetEntity>[].obs;
  final RxList<ColdStorageSignatureEntity> signatureHistory =
      <ColdStorageSignatureEntity>[].obs;
  final RxMap<String, double> fiatUsdRates = <String, double>{
    'USD': 1.0,
    'EUR': 1.087,
    'GBP': 1.265,
    'PKR': 0.00359,
    'AED': 0.272,
  }.obs;

  final RxString selectedAssetId = 'cs_btc'.obs;
  final RxBool isLoading = false.obs;
  final RxBool isSyncing = false.obs;
  final RxBool isDerivingKey = false.obs;
  final RxBool isSigning = false.obs;

  final Rx<SigningPayloadType> selectedPayloadType =
      SigningPayloadType.messageAttestation.obs;
  final Rx<ColdStorageSignatureEntity?> lastSignature =
      Rx<ColdStorageSignatureEntity?>(null);

  final TextEditingController payloadController = TextEditingController(
    text: 'Attest ownership of cold-storage reserve address',
  );
  final TextEditingController converterAmountController = TextEditingController(
    text: '0.25',
  );

  final RxString converterSource = 'BTC'.obs;
  final RxString converterTarget = 'USD'.obs;
  final RxDouble converterAmount = 0.25.obs;

  @override
  void onInit() {
    super.onInit();
    loadBridgeData();
  }

  @override
  void onClose() {
    payloadController.dispose();
    converterAmountController.dispose();
    super.onClose();
  }

  CryptoAssetEntity? get selectedAsset {
    return assets.firstWhereOrNull((a) => a.id == selectedAssetId.value) ??
        (assets.isNotEmpty ? assets.first : null);
  }

  double get totalColdStorageUsd =>
      assets.fold(0.0, (sum, asset) => sum + asset.balanceUsd);

  List<String> get cryptoCodes => assets.map((a) => a.symbol).toList();

  List<String> get fiatCodes => fiatUsdRates.keys.toList();

  List<String> get allConverterCodes => [...cryptoCodes, ...fiatCodes];

  Map<String, double> get combinedUsdRates {
    final rates = Map<String, double>.from(fiatUsdRates);
    for (final asset in assets) {
      rates[asset.symbol] = asset.priceUsd;
    }
    return rates;
  }

  CryptoFiatConversionQuote get conversionQuote {
    return ColdStorageCryptoService.calculateConversion(
      sourceCode: converterSource.value,
      targetCode: converterTarget.value,
      sourceAmount: converterAmount.value,
      usdRates: combinedUsdRates,
    );
  }

  void selectAsset(String assetId) {
    selectedAssetId.value = assetId;
    update();
  }

  void selectPayloadType(SigningPayloadType type) {
    selectedPayloadType.value = type;
    update();
  }

  void setConverterSource(String code) {
    converterSource.value = code;
    if (converterTarget.value == code) {
      final fallback = allConverterCodes.firstWhereOrNull((c) => c != code);
      if (fallback != null) {
        converterTarget.value = fallback;
      }
    }
    update();
  }

  void setConverterTarget(String code) {
    converterTarget.value = code;
    if (converterSource.value == code) {
      final fallback = allConverterCodes.firstWhereOrNull((c) => c != code);
      if (fallback != null) {
        converterSource.value = fallback;
      }
    }
    update();
  }

  void setConverterAmount(double amount) {
    converterAmount.value = amount > 0 ? amount : 0.0;
    update();
  }

  void swapConverterDirection() {
    final previousSource = converterSource.value;
    converterSource.value = converterTarget.value;
    converterTarget.value = previousSource;
    update();
  }

  Future<void> loadBridgeData() async {
    isLoading.value = true;
    try {
      final loadedAssets = await _coldStorageRepository.getTrackedAssets();
      final loadedSignatures = await _coldStorageRepository
          .getSignatureHistory();
      final wallets = await _vaultRepository.getWallets();

      if (wallets.isNotEmpty) {
        final updatedRates = <String, double>{};
        for (final w in wallets) {
          updatedRates[w.currency] = w.exchangeRateToUsd;
        }
        fiatUsdRates.assignAll(updatedRates);
      }

      assets.assignAll(loadedAssets);
      signatureHistory.assignAll(loadedSignatures);

      if (loadedAssets.isNotEmpty &&
          !loadedAssets.any((a) => a.id == selectedAssetId.value)) {
        selectedAssetId.value = loadedAssets.first.id;
      }
      if (lastSignature.value == null && loadedSignatures.isNotEmpty) {
        lastSignature.value = loadedSignatures.first;
      }
    } catch (e) {
      AppFeedback.showError(message: 'Failed to load cold-storage bridge: $e');
    } finally {
      isLoading.value = false;
      update();
    }
  }

  Future<void> syncBalances() async {
    isSyncing.value = true;
    try {
      final refreshed = await _coldStorageRepository.syncReadOnlyBalances();
      assets.assignAll(refreshed);
      AppFeedback.showSuccess(
        title: 'Read-Only Bridge Synced',
        message: 'Refreshed BTC, ETH, and USDC watch-only oracle valuations.',
      );
    } catch (e) {
      AppFeedback.showError(message: 'Cold-storage sync failed: $e');
    } finally {
      isSyncing.value = false;
      update();
    }
  }

  Future<CryptoAssetEntity?> deriveNewPublicKey() async {
    final asset = selectedAsset;
    if (asset == null) return null;

    isDerivingKey.value = true;
    try {
      final updated = await _coldStorageRepository.deriveNextPublicKey(
        asset.id,
      );
      final idx = assets.indexWhere((a) => a.id == updated.id);
      if (idx != -1) {
        assets[idx] = updated;
      }
      AppFeedback.showSuccess(
        title: 'Public Key Derived',
        message:
            'Derived ${updated.symbol} watch-only key at ${updated.derivationPath}.',
      );
      return updated;
    } catch (e) {
      AppFeedback.showError(message: 'Key derivation failed: $e');
      return null;
    } finally {
      isDerivingKey.value = false;
      update();
    }
  }

  Future<ColdStorageSignatureEntity?> signOfflinePayload({
    String? customPayload,
  }) async {
    final asset = selectedAsset;
    if (asset == null) return null;

    final payloadText = (customPayload ?? payloadController.text).trim();
    if (payloadText.length < 5) {
      AppFeedback.showError(
        message: 'Enter a payload description (minimum 5 characters)',
      );
      return null;
    }

    isSigning.value = true;
    try {
      final authResult = await _biometricBridge.authenticate(
        title: 'Air-Gapped Cold-Storage Sign',
        reason:
            'Authorize offline ${asset.symbol} signature at ${asset.derivationPath}',
      );

      if (!authResult.authenticated) {
        AppFeedback.showError(
          message: 'Biometric hardware approval cancelled or failed',
        );
        return null;
      }

      final sig = await _coldStorageRepository.signPayloadOffline(
        assetId: asset.id,
        payloadText: payloadText,
        payloadType: selectedPayloadType.value,
        enclaveAuthToken: authResult.token,
      );

      lastSignature.value = sig;
      signatureHistory.insert(0, sig);

      AppFeedback.showSuccess(
        title: 'Offline Signature Sealed',
        message:
            'Generated ${sig.assetSymbol} air-gapped cryptogram without exposing keys.',
      );
      return sig;
    } catch (e) {
      AppFeedback.showError(message: 'Offline signing failed: $e');
      return null;
    } finally {
      isSigning.value = false;
      update();
    }
  }
}
