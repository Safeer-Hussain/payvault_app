import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/multisig_approval_entity.dart';
import '../../domain/repositories/multisig_repository.dart';
import '../datasources/local_database.dart';
import '../models/multisig_approval_model.dart';
import '../models/transaction_model.dart';

class MultiSigRepositoryImpl implements MultiSigRepository {
  final Uuid _uuid = const Uuid();

  Future<Database> _preparedDb() async {
    final db = await AppDatabase.database;
    await AppDatabase.ensureMultiSigInitialized(db);
    return db;
  }

  @override
  Future<List<MultiSigApprovalEntity>> getApprovalQueue() async {
    final db = await _preparedDb();
    final maps = await db.query(
      'multisig_approvals',
      orderBy: 'createdAt DESC',
    );
    return maps.map((m) => MultiSigApprovalModel.fromMap(m)).toList();
  }

  @override
  Future<MultiSigApprovalEntity> createPendingApproval({
    required String recipientName,
    required String recipientHandle,
    required String currency,
    required double amount,
    required double usdEquivalent,
    required String memo,
    required String primaryOfficerName,
    required String primaryBiometricToken,
  }) async {
    final db = await _preparedDb();
    final model = MultiSigApprovalModel(
      id: 'msig_${_uuid.v4().substring(0, 8)}',
      recipientName: recipientName,
      recipientHandle: recipientHandle,
      currency: currency,
      amount: amount,
      usdEquivalent: usdEquivalent,
      memo: memo.isNotEmpty ? memo : 'High-Value Corporate Wire',
      primaryOfficerName: primaryOfficerName,
      primaryBiometricToken: primaryBiometricToken,
      status: MultiSigApprovalStatus.pendingSecondOfficer,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );

    await db.insert(
      'multisig_approvals',
      model.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return model;
  }

  @override
  Future<MultiSigApprovalEntity> approveAndSettleBySecondOfficer({
    required String approvalId,
    required String secondOfficerName,
    required String secondOfficerBiometricToken,
    required String secondOfficerSignature,
  }) async {
    final db = await _preparedDb();
    late MultiSigApprovalModel updatedModel;

    await db.transaction((txn) async {
      final approvalMaps = await txn.query(
        'multisig_approvals',
        where: 'id = ?',
        whereArgs: [approvalId],
        limit: 1,
      );
      if (approvalMaps.isEmpty) {
        throw Exception('Multi-Sig approval record not found');
      }

      final current = MultiSigApprovalModel.fromMap(approvalMaps.first);
      if (!current.isPending) {
        throw Exception(
          'Transfer ${current.id} has already been resolved (${current.statusLabel})',
        );
      }

      final walletMaps = await txn.query(
        'wallets',
        where: 'currency = ?',
        whereArgs: [current.currency],
        limit: 1,
      );
      if (walletMaps.isEmpty) {
        throw Exception('Source vault wallet ${current.currency} not found');
      }

      final currentBal = (walletMaps.first['balance'] as num).toDouble();
      if (currentBal < current.amount) {
        throw Exception(
          'Insufficient balance in ${current.currency} vault to settle wire',
        );
      }

      // 1. Atomically deduct wallet balance upon second officer approval
      await txn.update(
        'wallets',
        {'balance': currentBal - current.amount},
        where: 'currency = ?',
        whereArgs: [current.currency],
      );

      // 2. Append dual-authorized settlement transaction to ledger
      final nowEpoch = DateTime.now().millisecondsSinceEpoch;
      final txId = 'tx_msig_${_uuid.v4().substring(0, 8)}';
      final txModel = TransactionModel(
        id: txId,
        title: 'Multi-Sig Wire: ${current.recipientName}',
        subtitle: '${current.memo} • Co-signed by $secondOfficerName',
        amount: current.amount,
        currency: current.currency,
        timestamp: nowEpoch,
        category: 'Investment',
        status: 'Completed',
        type: 'debit',
        referenceId: 'MSIG-${_uuid.v4().substring(0, 8).toUpperCase()}',
      );
      await txn.insert(
        'transactions',
        txModel.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      // 3. Update multi-sig record status
      updatedModel = MultiSigApprovalModel.fromEntity(
        current.copyWith(
          secondOfficerName: secondOfficerName,
          secondOfficerBiometricToken: secondOfficerBiometricToken,
          secondOfficerSignature: secondOfficerSignature,
          status: MultiSigApprovalStatus.approvedAndSettled,
          resolvedAt: nowEpoch,
          settledTransactionId: txId,
        ),
      );

      await txn.update(
        'multisig_approvals',
        updatedModel.toMap(),
        where: 'id = ?',
        whereArgs: [approvalId],
      );
    });

    return updatedModel;
  }

  @override
  Future<MultiSigApprovalEntity> rejectApproval({
    required String approvalId,
    required String secondOfficerName,
    required String reason,
  }) async {
    final db = await _preparedDb();
    final approvalMaps = await db.query(
      'multisig_approvals',
      where: 'id = ?',
      whereArgs: [approvalId],
      limit: 1,
    );
    if (approvalMaps.isEmpty) {
      throw Exception('Multi-Sig approval record not found');
    }

    final current = MultiSigApprovalModel.fromMap(approvalMaps.first);
    if (!current.isPending) {
      throw Exception('Transfer ${current.id} has already been resolved');
    }

    final updated = MultiSigApprovalModel.fromEntity(
      current.copyWith(
        secondOfficerName: secondOfficerName,
        rejectionReason: reason.trim().isNotEmpty
            ? reason.trim()
            : 'Compliance officer hold',
        status: MultiSigApprovalStatus.rejected,
        resolvedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );

    await db.update(
      'multisig_approvals',
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [approvalId],
    );

    return updated;
  }
}
