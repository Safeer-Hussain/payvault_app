import '../../domain/entities/crypto_asset_entity.dart';

class CryptoAssetModel extends CryptoAssetEntity {
  const CryptoAssetModel({
    required super.id,
    required super.symbol,
    required super.name,
    required super.network,
    required super.derivationPath,
    required super.extendedPublicKey,
    required super.depositAddress,
    required super.balance,
    required super.priceUsd,
    required super.change24hPercent,
    required super.lastSyncedAt,
    super.isReadOnly = true,
  });

  factory CryptoAssetModel.fromEntity(CryptoAssetEntity entity) {
    return CryptoAssetModel(
      id: entity.id,
      symbol: entity.symbol,
      name: entity.name,
      network: entity.network,
      derivationPath: entity.derivationPath,
      extendedPublicKey: entity.extendedPublicKey,
      depositAddress: entity.depositAddress,
      balance: entity.balance,
      priceUsd: entity.priceUsd,
      change24hPercent: entity.change24hPercent,
      lastSyncedAt: entity.lastSyncedAt,
      isReadOnly: entity.isReadOnly,
    );
  }

  factory CryptoAssetModel.fromMap(Map<String, dynamic> map) {
    return CryptoAssetModel(
      id: map['id'] as String,
      symbol: map['symbol'] as String,
      name: map['name'] as String,
      network: map['network'] as String,
      derivationPath: map['derivationPath'] as String,
      extendedPublicKey: map['extendedPublicKey'] as String,
      depositAddress: map['depositAddress'] as String,
      balance: (map['balance'] as num).toDouble(),
      priceUsd: (map['priceUsd'] as num).toDouble(),
      change24hPercent: (map['change24hPercent'] as num).toDouble(),
      lastSyncedAt: map['lastSyncedAt'] as int,
      isReadOnly: (map['isReadOnly'] as int? ?? 1) == 1,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'symbol': symbol,
      'name': name,
      'network': network,
      'derivationPath': derivationPath,
      'extendedPublicKey': extendedPublicKey,
      'depositAddress': depositAddress,
      'balance': balance,
      'priceUsd': priceUsd,
      'change24hPercent': change24hPercent,
      'lastSyncedAt': lastSyncedAt,
      'isReadOnly': isReadOnly ? 1 : 0,
    };
  }
}

class ColdStorageSignatureModel extends ColdStorageSignatureEntity {
  const ColdStorageSignatureModel({
    required super.id,
    required super.assetSymbol,
    required super.derivationPath,
    required super.publicKey,
    required super.payloadDigest,
    required super.offlineSignature,
    required super.airGapQrPayload,
    required super.signedAt,
    required super.payloadType,
    required super.memo,
  });

  factory ColdStorageSignatureModel.fromEntity(
    ColdStorageSignatureEntity entity,
  ) {
    return ColdStorageSignatureModel(
      id: entity.id,
      assetSymbol: entity.assetSymbol,
      derivationPath: entity.derivationPath,
      publicKey: entity.publicKey,
      payloadDigest: entity.payloadDigest,
      offlineSignature: entity.offlineSignature,
      airGapQrPayload: entity.airGapQrPayload,
      signedAt: entity.signedAt,
      payloadType: entity.payloadType,
      memo: entity.memo,
    );
  }

  factory ColdStorageSignatureModel.fromMap(Map<String, dynamic> map) {
    return ColdStorageSignatureModel(
      id: map['id'] as String,
      assetSymbol: map['assetSymbol'] as String,
      derivationPath: map['derivationPath'] as String,
      publicKey: map['publicKey'] as String,
      payloadDigest: map['payloadDigest'] as String,
      offlineSignature: map['offlineSignature'] as String,
      airGapQrPayload: map['airGapQrPayload'] as String,
      signedAt: map['signedAt'] as int,
      payloadType: SigningPayloadType.values.firstWhere(
        (e) => e.name == (map['payloadType'] as String),
        orElse: () => SigningPayloadType.messageAttestation,
      ),
      memo: map['memo'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'assetSymbol': assetSymbol,
      'derivationPath': derivationPath,
      'publicKey': publicKey,
      'payloadDigest': payloadDigest,
      'offlineSignature': offlineSignature,
      'airGapQrPayload': airGapQrPayload,
      'signedAt': signedAt,
      'payloadType': payloadType.name,
      'memo': memo,
    };
  }
}
