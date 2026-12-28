import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../domain/entities/crypto_asset_entity.dart';

class DerivedKeyMaterial {
  final String derivationPath;
  final String extendedPublicKey;
  final String depositAddress;

  const DerivedKeyMaterial({
    required this.derivationPath,
    required this.extendedPublicKey,
    required this.depositAddress,
  });
}

abstract final class ColdStorageCryptoService {
  static const String masterFingerprint = 'PV-HSM-7A9C3E1F';
  static const double bridgeSpreadRate = 0.0015; // 0.15% simulated spread
  static const String _signingKeySeed =
      'PAYVAULT-AIRGAPPED-COLD-STORAGE-SIGNER-V1';
  static const Set<String> cryptoSymbols = {'BTC', 'ETH', 'USDC'};

  /// Increments the leaf index of a BIP-32/44/84 derivation path.
  static String incrementDerivationPath(String currentPath) {
    final slashIndex = currentPath.lastIndexOf('/');
    if (slashIndex == -1 || slashIndex == currentPath.length - 1) {
      return '$currentPath/1';
    }
    final prefix = currentPath.substring(0, slashIndex);
    final rawIndex = currentPath.substring(slashIndex + 1);
    final parsed = int.tryParse(rawIndex) ?? 0;
    return '$prefix/${parsed + 1}';
  }

  /// Deterministically derives a simulated hardware public key and watch-only address.
  static DerivedKeyMaterial derivePublicKey({
    required String symbol,
    required String derivationPath,
    String fingerprint = masterFingerprint,
  }) {
    final normalizedSymbol = symbol.toUpperCase();
    final keySeed = '$fingerprint|$normalizedSymbol|$derivationPath';
    final pubDigest = sha256.convert(utf8.encode(keySeed)).toString();
    final addrDigest = sha256
        .convert(utf8.encode('ADDR|$normalizedSymbol|$pubDigest'))
        .toString();

    if (normalizedSymbol == 'BTC') {
      final zpub = 'zpub6r${pubDigest.substring(0, 40)}';
      final address = 'bc1q${addrDigest.substring(0, 38)}';
      return DerivedKeyMaterial(
        derivationPath: derivationPath,
        extendedPublicKey: zpub,
        depositAddress: address,
      );
    }

    final ethPubKey = '0x04${pubDigest.substring(0, 40)}';
    final ethAddress = '0x${addrDigest.substring(0, 40).toUpperCase()}';
    return DerivedKeyMaterial(
      derivationPath: derivationPath,
      extendedPublicKey: ethPubKey,
      depositAddress: ethAddress,
    );
  }

  /// Computes a deterministic SHA-256 digest of a canonical payload string.
  static String computePayloadDigest(String payload) {
    return sha256.convert(utf8.encode(payload.trim())).toString();
  }

  /// Produces an offline air-gapped HMAC-SHA256 signature and QR verification payload.
  static ({String signature, String qrPayload}) signAirGappedPayload({
    required String assetSymbol,
    required String derivationPath,
    required String publicKey,
    required String payloadDigest,
    required String enclaveAuthToken,
    required int signedAtEpochMs,
  }) {
    final normalizedSymbol = assetSymbol.toUpperCase();
    final canonical =
        '$normalizedSymbol|$derivationPath|$publicKey|$payloadDigest|$enclaveAuthToken|$signedAtEpochMs';
    final hmac = Hmac(sha256, utf8.encode(_signingKeySeed));
    final rawSig = hmac.convert(utf8.encode(canonical)).toString();
    final signature =
        'PV-CSIG-$normalizedSymbol-${rawSig.substring(0, 24).toUpperCase()}';

    final qrPayload = jsonEncode({
      'protocol': 'payvault-airgap-v1',
      'asset': normalizedSymbol,
      'path': derivationPath,
      'digest': payloadDigest.substring(0, 24),
      'sig': signature,
      'ts': signedAtEpochMs,
    });

    return (signature: signature, qrPayload: qrPayload);
  }

  /// Verifies an offline cold-storage signature deterministically.
  static bool verifyOfflineSignature({
    required String assetSymbol,
    required String derivationPath,
    required String publicKey,
    required String payloadDigest,
    required String enclaveAuthToken,
    required int signedAtEpochMs,
    required String signature,
  }) {
    final recomputed = signAirGappedPayload(
      assetSymbol: assetSymbol,
      derivationPath: derivationPath,
      publicKey: publicKey,
      payloadDigest: payloadDigest,
      enclaveAuthToken: enclaveAuthToken,
      signedAtEpochMs: signedAtEpochMs,
    );
    return recomputed.signature == signature;
  }

  /// Computes a live conversion quote between crypto and fiat vaults using USD parity rates.
  static CryptoFiatConversionQuote calculateConversion({
    required String sourceCode,
    required String targetCode,
    required double sourceAmount,
    required Map<String, double> usdRates,
  }) {
    final src = sourceCode.toUpperCase();
    final tgt = targetCode.toUpperCase();
    final safeAmount = sourceAmount > 0 ? sourceAmount : 0.0;
    final srcUsdRate = usdRates[src] ?? 1.0;
    final tgtUsdRate = usdRates[tgt] ?? 1.0;
    final exchangeRate = tgtUsdRate > 0 ? (srcUsdRate / tgtUsdRate) : 0.0;

    final grossTarget = safeAmount * exchangeRate;
    final feeAmount = safeAmount * bridgeSpreadRate;
    final feeUsd = feeAmount * srcUsdRate;
    final netTarget = grossTarget * (1.0 - bridgeSpreadRate);

    final isCryptoToFiat =
        cryptoSymbols.contains(src) && !cryptoSymbols.contains(tgt);

    return CryptoFiatConversionQuote(
      sourceCode: src,
      targetCode: tgt,
      sourceAmount: safeAmount,
      targetAmount: netTarget,
      exchangeRate: exchangeRate,
      bridgeFeeAmount: feeAmount,
      bridgeFeeUsd: feeUsd,
      isCryptoToFiat: isCryptoToFiat,
    );
  }
}
