import '../entities/crypto_asset_entity.dart';

abstract class ColdStorageRepository {
  Future<List<CryptoAssetEntity>> getTrackedAssets();

  Future<List<CryptoAssetEntity>> syncReadOnlyBalances();

  Future<CryptoAssetEntity> deriveNextPublicKey(String assetId);

  Future<ColdStorageSignatureEntity> signPayloadOffline({
    required String assetId,
    required String payloadText,
    required SigningPayloadType payloadType,
    required String enclaveAuthToken,
  });

  Future<List<ColdStorageSignatureEntity>> getSignatureHistory();
}
