import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pay_vault/core/crypto/cold_storage_crypto_service.dart';
import 'package:pay_vault/domain/entities/crypto_asset_entity.dart';
import 'package:pay_vault/presentation/vault/cold_storage_controller.dart';

import '../helpers/mock_repositories.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeColdStorageRepository fakeColdRepo;
  late FakeVaultRepository fakeVaultRepo;
  late FakeBiometricBridge fakeBiometric;
  late ColdStorageController controller;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    fakeColdRepo = FakeColdStorageRepository();
    fakeVaultRepo = FakeVaultRepository();
    fakeBiometric = FakeBiometricBridge(prefs);
    controller = ColdStorageController(
      fakeColdRepo,
      fakeVaultRepo,
      fakeBiometric,
    );
  });

  tearDown(() {
    controller.onClose();
  });

  group('ColdStorageCryptoService Unit Tests', () {
    test('Increments BIP derivation path leaf index cleanly', () {
      expect(
        ColdStorageCryptoService.incrementDerivationPath("m/84'/0'/0'/0/0"),
        equals("m/84'/0'/0'/0/1"),
      );
      expect(
        ColdStorageCryptoService.incrementDerivationPath("m/44'/60'/0'/0/14"),
        equals("m/44'/60'/0'/0/15"),
      );
    });

    test(
      'Derives deterministic hardware public keys and chain-specific addresses',
      () {
        final btc0 = ColdStorageCryptoService.derivePublicKey(
          symbol: 'BTC',
          derivationPath: "m/84'/0'/0'/0/0",
        );
        final btc0Again = ColdStorageCryptoService.derivePublicKey(
          symbol: 'BTC',
          derivationPath: "m/84'/0'/0'/0/0",
        );
        final btc1 = ColdStorageCryptoService.derivePublicKey(
          symbol: 'BTC',
          derivationPath: "m/84'/0'/0'/0/1",
        );

        expect(btc0.extendedPublicKey, equals(btc0Again.extendedPublicKey));
        expect(btc0.depositAddress, startsWith('bc1q'));
        expect(btc0.extendedPublicKey, startsWith('zpub6r'));
        expect(btc0.depositAddress, isNot(equals(btc1.depositAddress)));

        final eth0 = ColdStorageCryptoService.derivePublicKey(
          symbol: 'ETH',
          derivationPath: "m/44'/60'/0'/0/0",
        );
        expect(eth0.extendedPublicKey, startsWith('0x04'));
        expect(eth0.depositAddress, startsWith('0x'));
      },
    );

    test(
      'Signs and verifies air-gapped payload cryptogram deterministically',
      () {
        final key = ColdStorageCryptoService.derivePublicKey(
          symbol: 'ETH',
          derivationPath: "m/44'/60'/0'/0/0",
        );
        final digest = ColdStorageCryptoService.computePayloadDigest(
          'Approve treasury settlement batch #42',
        );
        const ts = 1790000000000;

        final result = ColdStorageCryptoService.signAirGappedPayload(
          assetSymbol: 'ETH',
          derivationPath: key.derivationPath,
          publicKey: key.extendedPublicKey,
          payloadDigest: digest,
          enclaveAuthToken: 'PV-ENCLAVE-TOKEN',
          signedAtEpochMs: ts,
        );

        expect(result.signature, startsWith('PV-CSIG-ETH-'));
        final decodedQr = jsonDecode(result.qrPayload) as Map<String, dynamic>;
        expect(decodedQr['protocol'], equals('payvault-airgap-v1'));
        expect(decodedQr['asset'], equals('ETH'));
        expect(decodedQr['sig'], equals(result.signature));

        final valid = ColdStorageCryptoService.verifyOfflineSignature(
          assetSymbol: 'ETH',
          derivationPath: key.derivationPath,
          publicKey: key.extendedPublicKey,
          payloadDigest: digest,
          enclaveAuthToken: 'PV-ENCLAVE-TOKEN',
          signedAtEpochMs: ts,
          signature: result.signature,
        );
        expect(valid, isTrue);

        final tampered = ColdStorageCryptoService.verifyOfflineSignature(
          assetSymbol: 'ETH',
          derivationPath: key.derivationPath,
          publicKey: key.extendedPublicKey,
          payloadDigest: digest,
          enclaveAuthToken: 'PV-TAMPERED-TOKEN',
          signedAtEpochMs: ts,
          signature: result.signature,
        );
        expect(tampered, isFalse);
      },
    );

    test('Calculates bidirectional crypto-to-fiat and fiat-to-crypto quotes with 0.15% spread', () {
      const rates = {
        'BTC': 90000.0,
        'ETH': 3000.0,
        'USDC': 1.0,
        'USD': 1.0,
        'EUR': 1.10,
      };

      final btcToUsd = ColdStorageCryptoService.calculateConversion(
        sourceCode: 'BTC',
        targetCode: 'USD',
        sourceAmount: 0.5,
        usdRates: rates,
      );
      // Gross = 45,000 USD, spread = 0.15% => fee = 67.50, net = 44,932.50
      expect(btcToUsd.isCryptoToFiat, isTrue);
      expect(btcToUsd.exchangeRate, equals(90000.0));
      expect(btcToUsd.bridgeFeeUsd, closeTo(67.50, 0.01));
      expect(btcToUsd.targetAmount, closeTo(44932.50, 0.01));

      final eurToEth = ColdStorageCryptoService.calculateConversion(
        sourceCode: 'EUR',
        targetCode: 'ETH',
        sourceAmount: 3000.0,
        usdRates: rates,
      );
      // 3000 EUR = 3300 USD -> gross ETH = 1.10 -> net = 1.10 * (1 - 0.0015)
      expect(eurToEth.isCryptoToFiat, isFalse);
      expect(eurToEth.targetAmount, closeTo(1.10 * 0.9985, 0.0001));
    });
  });

  group('ColdStorageController State & Workflow Tests', () {
    test(
      'Loads BTC/ETH/USDC read-only balances and computes total USD valuation',
      () async {
        await controller.loadBridgeData();

        expect(controller.assets.length, equals(3));
        expect(controller.assets.every((a) => a.isReadOnly), isTrue);
        // 1.5 * 90000 + 10 * 3000 + 25000 * 1 = 135000 + 30000 + 25000 = 190000
        expect(controller.totalColdStorageUsd, closeTo(190000.0, 0.01));
        expect(controller.signatureHistory.length, equals(1));
      },
    );

    test('Syncs read-only oracle valuations without mutating custody coin quantities', () async {
      await controller.loadBridgeData();
      final btcQtyBefore = controller.assets
          .firstWhere((a) => a.symbol == 'BTC')
          .balance;
      final btcPriceBefore = controller.assets
          .firstWhere((a) => a.symbol == 'BTC')
          .priceUsd;

      await controller.syncBalances();

      final btcAfter = controller.assets.firstWhere((a) => a.symbol == 'BTC');
      expect(btcAfter.balance, equals(btcQtyBefore));
      expect(btcAfter.priceUsd, isNot(equals(btcPriceBefore)));
    });

    test(
      'Derives next public key index and updates selected watch-only address',
      () async {
        await controller.loadBridgeData();
        controller.selectAsset('cs_btc');
        final initialPath = controller.selectedAsset!.derivationPath;
        final initialAddr = controller.selectedAsset!.depositAddress;

        final derived = await controller.deriveNewPublicKey();

        expect(derived, isNotNull);
        expect(initialPath, equals("m/84'/0'/0'/0/0"));
        expect(derived!.derivationPath, equals("m/84'/0'/0'/0/1"));
        expect(derived.depositAddress, isNot(equals(initialAddr)));
      },
    );

    test('Offline air-gapped signing enforces biometrics and persists signature history', () async {
      await controller.loadBridgeData();
      controller.selectAsset('cs_eth');
      controller.selectPayloadType(SigningPayloadType.withdrawalApproval);

      // Biometric denial blocks offline signature creation
      fakeBiometric.shouldAuthenticate = false;
      final denied = await controller.signOfflinePayload(
        customPayload: 'Authorize cold vault transfer rehearsal',
      );
      expect(denied, isNull);
      expect(controller.signatureHistory.length, equals(1));

      // Approved biometrics creates verified signature
      fakeBiometric.shouldAuthenticate = true;
      final sig = await controller.signOfflinePayload(
        customPayload: 'Authorize cold vault transfer rehearsal',
      );
      expect(sig, isNotNull);
      expect(sig!.assetSymbol, equals('ETH'));
      expect(sig.payloadType, equals(SigningPayloadType.withdrawalApproval));
      expect(sig.offlineSignature, startsWith('PV-CSIG-ETH-'));
      expect(controller.signatureHistory.length, equals(2));
      expect(controller.lastSignature.value?.id, equals(sig.id));
    });

    test(
      'Swaps converter direction and recalculates live cross-rate quote',
      () async {
        await controller.loadBridgeData();
        controller.setConverterSource('BTC');
        controller.setConverterTarget('USD');
        controller.setConverterAmount(1.0);

        expect(controller.conversionQuote.isCryptoToFiat, isTrue);
        expect(
          controller.conversionQuote.targetAmount,
          closeTo(90000.0 * 0.9985, 0.01),
        );

        controller.swapConverterDirection();
        expect(controller.converterSource.value, equals('USD'));
        expect(controller.converterTarget.value, equals('BTC'));
        expect(controller.conversionQuote.isCryptoToFiat, isFalse);

        // Selecting target identical to source auto-rotates source cleanly
        controller.setConverterTarget('USD');
        expect(controller.converterSource.value, isNot(equals('USD')));
      },
    );
  });
}
