import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/crypto/cold_storage_crypto_service.dart';
import '../../domain/entities/crypto_asset_entity.dart';
import '../../domain/repositories/cold_storage_repository.dart';
import '../datasources/local_database.dart';
import '../models/crypto_asset_model.dart';

class ColdStorageRepositoryImpl implements ColdStorageRepository {
  final Uuid _uuid = const Uuid();
  int _syncTick = 0;

  Future<Database> _preparedDb() async {
    final db = await AppDatabase.database;
    await AppDatabase.ensureColdStorageInitialized(db);
    return db;
  }

  @override
  Future<List<CryptoAssetEntity>> getTrackedAssets() async {
    final db = await _preparedDb();
    final maps = await db.query('crypto_cold_assets', orderBy: 'id ASC');
    return maps.map((m) => CryptoAssetModel.fromMap(m)).toList();
  }

  @override
  Future<List<CryptoAssetEntity>> syncReadOnlyBalances() async {
    final db = await _preparedDb();
    _syncTick++;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final maps = await db.query('crypto_cold_assets', orderBy: 'id ASC');

    // Simulate minor read-only oracle price movement without altering custody balances.
    final driftFactor = _syncTick.isOdd ? 1.0035 : 0.9975;

    for (final row in maps) {
      final asset = CryptoAssetModel.fromMap(row);
      final updatedPrice = asset.symbol == 'USDC'
          ? 1.00
          : double.parse((asset.priceUsd * driftFactor).toStringAsFixed(2));
      final updatedDelta = asset.symbol == 'USDC'
          ? 0.01
          : double.parse(
              (asset.change24hPercent + (_syncTick.isOdd ? 0.14 : -0.09))
                  .toStringAsFixed(2),
            );

      await db.update(
        'crypto_cold_assets',
        {
          'priceUsd': updatedPrice,
          'change24hPercent': updatedDelta,
          'lastSyncedAt': nowMs,
        },
        where: 'id = ?',
        whereArgs: [asset.id],
      );
    }

    return getTrackedAssets();
  }

  @override
  Future<CryptoAssetEntity> deriveNextPublicKey(String assetId) async {
    final db = await _preparedDb();
    final rows = await db.query(
      'crypto_cold_assets',
      where: 'id = ?',
      whereArgs: [assetId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw Exception('Cold-storage asset not found: $assetId');
    }

    final current = CryptoAssetModel.fromMap(rows.first);
    final nextPath = ColdStorageCryptoService.incrementDerivationPath(
      current.derivationPath,
    );
    final derived = ColdStorageCryptoService.derivePublicKey(
      symbol: current.symbol,
      derivationPath: nextPath,
    );

    final updated = CryptoAssetModel.fromEntity(
      current.copyWith(
        derivationPath: derived.derivationPath,
        extendedPublicKey: derived.extendedPublicKey,
        depositAddress: derived.depositAddress,
        lastSyncedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );

    await db.update(
      'crypto_cold_assets',
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [assetId],
    );

    return updated;
  }

  @override
  Future<ColdStorageSignatureEntity> signPayloadOffline({
    required String assetId,
    required String payloadText,
    required SigningPayloadType payloadType,
    required String enclaveAuthToken,
  }) async {
    final db = await _preparedDb();
    final rows = await db.query(
      'crypto_cold_assets',
      where: 'id = ?',
      whereArgs: [assetId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw Exception('Cold-storage asset not found: $assetId');
    }

    final asset = CryptoAssetModel.fromMap(rows.first);
    final trimmedMemo = payloadText.trim();
    final digest = ColdStorageCryptoService.computePayloadDigest(trimmedMemo);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final signed = ColdStorageCryptoService.signAirGappedPayload(
      assetSymbol: asset.symbol,
      derivationPath: asset.derivationPath,
      publicKey: asset.extendedPublicKey,
      payloadDigest: digest,
      enclaveAuthToken: enclaveAuthToken,
      signedAtEpochMs: nowMs,
    );

    final model = ColdStorageSignatureModel(
      id: 'csig_${_uuid.v4().substring(0, 8)}',
      assetSymbol: asset.symbol,
      derivationPath: asset.derivationPath,
      publicKey: asset.extendedPublicKey,
      payloadDigest: digest,
      offlineSignature: signed.signature,
      airGapQrPayload: signed.qrPayload,
      signedAt: nowMs,
      payloadType: payloadType,
      memo: trimmedMemo,
    );

    await db.insert(
      'cold_storage_signatures',
      model.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    return model;
  }

  @override
  Future<List<ColdStorageSignatureEntity>> getSignatureHistory() async {
    final db = await _preparedDb();
    final maps = await db.query(
      'cold_storage_signatures',
      orderBy: 'signedAt DESC',
    );
    return maps.map((m) => ColdStorageSignatureModel.fromMap(m)).toList();
  }
}
