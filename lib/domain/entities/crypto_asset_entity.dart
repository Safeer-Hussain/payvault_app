import 'package:intl/intl.dart';

enum SigningPayloadType {
  withdrawalApproval,
  messageAttestation,
  addressOwnership,
}

extension SigningPayloadTypeLabel on SigningPayloadType {
  String get displayName {
    switch (this) {
      case SigningPayloadType.withdrawalApproval:
        return 'Withdrawal Approval';
      case SigningPayloadType.messageAttestation:
        return 'Message Attestation';
      case SigningPayloadType.addressOwnership:
        return 'Address Ownership';
    }
  }
}

class CryptoAssetEntity {
  final String id;
  final String symbol;
  final String name;
  final String network;
  final String derivationPath;
  final String extendedPublicKey;
  final String depositAddress;
  final double balance;
  final double priceUsd;
  final double change24hPercent;
  final int lastSyncedAt;
  final bool isReadOnly;

  const CryptoAssetEntity({
    required this.id,
    required this.symbol,
    required this.name,
    required this.network,
    required this.derivationPath,
    required this.extendedPublicKey,
    required this.depositAddress,
    required this.balance,
    required this.priceUsd,
    required this.change24hPercent,
    required this.lastSyncedAt,
    this.isReadOnly = true,
  });

  double get balanceUsd => balance * priceUsd;

  String get formattedBalance {
    final decimals = symbol == 'USDC' ? 2 : 4;
    return balance.toStringAsFixed(decimals);
  }

  String get formattedBalanceUsd =>
      NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(balanceUsd);

  String get formattedPriceUsd =>
      NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(priceUsd);

  String get formattedChange24h {
    final prefix = change24hPercent >= 0 ? '+' : '';
    return '$prefix${change24hPercent.toStringAsFixed(2)}%';
  }

  String get shortAddress {
    if (depositAddress.length <= 14) return depositAddress;
    return '${depositAddress.substring(0, 8)}...${depositAddress.substring(depositAddress.length - 6)}';
  }

  String get shortPublicKey {
    if (extendedPublicKey.length <= 20) return extendedPublicKey;
    return '${extendedPublicKey.substring(0, 12)}...${extendedPublicKey.substring(extendedPublicKey.length - 8)}';
  }

  CryptoAssetEntity copyWith({
    String? id,
    String? symbol,
    String? name,
    String? network,
    String? derivationPath,
    String? extendedPublicKey,
    String? depositAddress,
    double? balance,
    double? priceUsd,
    double? change24hPercent,
    int? lastSyncedAt,
    bool? isReadOnly,
  }) {
    return CryptoAssetEntity(
      id: id ?? this.id,
      symbol: symbol ?? this.symbol,
      name: name ?? this.name,
      network: network ?? this.network,
      derivationPath: derivationPath ?? this.derivationPath,
      extendedPublicKey: extendedPublicKey ?? this.extendedPublicKey,
      depositAddress: depositAddress ?? this.depositAddress,
      balance: balance ?? this.balance,
      priceUsd: priceUsd ?? this.priceUsd,
      change24hPercent: change24hPercent ?? this.change24hPercent,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      isReadOnly: isReadOnly ?? this.isReadOnly,
    );
  }
}

class ColdStorageSignatureEntity {
  final String id;
  final String assetSymbol;
  final String derivationPath;
  final String publicKey;
  final String payloadDigest;
  final String offlineSignature;
  final String airGapQrPayload;
  final int signedAt;
  final SigningPayloadType payloadType;
  final String memo;

  const ColdStorageSignatureEntity({
    required this.id,
    required this.assetSymbol,
    required this.derivationPath,
    required this.publicKey,
    required this.payloadDigest,
    required this.offlineSignature,
    required this.airGapQrPayload,
    required this.signedAt,
    required this.payloadType,
    required this.memo,
  });

  String get formattedSignedAt {
    final dt = DateTime.fromMillisecondsSinceEpoch(signedAt);
    return DateFormat('MMM dd, yyyy HH:mm').format(dt);
  }
}

class CryptoFiatConversionQuote {
  final String sourceCode;
  final String targetCode;
  final double sourceAmount;
  final double targetAmount;
  final double exchangeRate;
  final double bridgeFeeAmount;
  final double bridgeFeeUsd;
  final bool isCryptoToFiat;

  const CryptoFiatConversionQuote({
    required this.sourceCode,
    required this.targetCode,
    required this.sourceAmount,
    required this.targetAmount,
    required this.exchangeRate,
    required this.bridgeFeeAmount,
    required this.bridgeFeeUsd,
    required this.isCryptoToFiat,
  });
}
