import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pay_vault/domain/entities/multisig_approval_entity.dart';
import 'package:pay_vault/domain/repositories/multisig_repository.dart';
import 'package:pay_vault/presentation/transfers/multisig_controller.dart';
import 'package:pay_vault/presentation/transfers/transfer_controller.dart';

import '../helpers/mock_repositories.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeVaultRepository fakeVaultRepo;
  late FakeTransferRepository fakeTransferRepo;
  late FakeBiometricBridge fakeBiometricBridge;
  late FakeMultiSigRepository fakeMultiSigRepo;
  late TransferController transferController;
  late MultiSigController multiSigController;

  setUp(() async {
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    fakeVaultRepo = FakeVaultRepository();
    fakeTransferRepo = FakeTransferRepository();
    fakeBiometricBridge = FakeBiometricBridge(prefs);
    fakeMultiSigRepo = FakeMultiSigRepository(fakeVaultRepo, fakeTransferRepo);

    multiSigController = Get.put(
      MultiSigController(fakeMultiSigRepo, fakeBiometricBridge),
      permanent: true,
    );
    transferController = Get.put(
      TransferController(
        fakeTransferRepo,
        fakeVaultRepo,
        fakeBiometricBridge,
        fakeMultiSigRepo,
      ),
      permanent: true,
    );
  });

  tearDown(() {
    Get.reset();
  });

  group('MultiSig Threshold & Entity State Tests', () {
    test(
      'Dual-authorization strictly triggers for amounts exceeding \$5,000',
      () {
        expect(MultiSigRepository.requiresDualAuthorization(4999.99), isFalse);
        expect(MultiSigRepository.requiresDualAuthorization(5000.00), isFalse);
        expect(MultiSigRepository.requiresDualAuthorization(5000.01), isTrue);
        expect(MultiSigRepository.requiresDualAuthorization(15000.00), isTrue);
      },
    );

    test(
      'Multi-currency equivalence enforces \$5,000 USD limit accurately',
      () async {
        await transferController.loadData();

        // EUR exchange rate in FakeVaultRepository is 1.10 USD
        // 4000 EUR * 1.10 = 4400 USD -> Single officer
        expect(
          transferController.requiresDualAuthorization(4000.0, 'EUR'),
          isFalse,
        );

        // 4600 EUR * 1.10 = 5060 USD -> Dual authorization required
        expect(
          transferController.requiresDualAuthorization(4600.0, 'EUR'),
          isTrue,
        );
      },
    );

    test('Entity status helpers and copyWith preserve state integrity', () {
      final pending = MultiSigApprovalEntity(
        id: 'msig_test',
        recipientName: 'Global Vendor',
        recipientHandle: '@global.vendor',
        currency: 'USD',
        amount: 6000.0,
        usdEquivalent: 6000.0,
        memo: 'Server Rack Lease',
        primaryOfficerName: 'Safeer Hussain (CFO)',
        primaryBiometricToken: 'TOKEN-1',
        status: MultiSigApprovalStatus.pendingSecondOfficer,
        createdAt: 1700000000000,
      );

      expect(pending.isPending, isTrue);
      expect(pending.isApproved, isFalse);
      expect(pending.isRejected, isFalse);
      expect(pending.statusLabel, equals('AWAITING CO-SIGNER'));

      final settled = pending.copyWith(
        status: MultiSigApprovalStatus.approvedAndSettled,
        secondOfficerName: 'Elena Rostova (Treasury Director)',
        settledTransactionId: 'tx_123',
      );
      expect(settled.isApproved, isTrue);
      expect(settled.statusLabel, equals('DUAL-AUTH SETTLED'));
      expect(settled.settledTransactionId, equals('tx_123'));

      final rejected = pending.copyWith(
        status: MultiSigApprovalStatus.rejected,
        rejectionReason: 'Compliance Hold',
      );
      expect(rejected.isRejected, isTrue);
      expect(rejected.statusLabel, equals('REJECTED BY OFFICER'));
      expect(rejected.rejectionReason, equals('Compliance Hold'));
    });
  });

  group('TransferController Multi-Sig Routing Tests', () {
    test(
      'Transfer <= \$5,000 settles immediately without entering queue',
      () async {
        await transferController.loadData();
        await multiSigController.loadApprovals();
        final initialQueueLen = multiSigController.approvals.length;

        transferController.recipientController.text = '@sophia.v';
        transferController.amountController.text = '5000.00';
        transferController.selectedCurrency.value = 'USD';
        transferController.memoController.text = 'Boundary settlement';

        final success = await transferController.executeP2PTransfer();

        expect(success, isTrue);
        expect(
          transferController.lastSubmissionQueuedForMultiSig.value,
          isFalse,
        );
        expect(fakeTransferRepo.mockTransactions.length, equals(1));
        expect(multiSigController.approvals.length, equals(initialQueueLen));
      },
    );

    test(
      'Transfer > \$5,000 queues pending approval and defers settlement',
      () async {
        await transferController.loadData();
        await multiSigController.loadApprovals();
        final initialQueueLen = multiSigController.approvals.length;

        transferController.recipientController.text = 'Acme Aerospace Ltd';
        transferController.amountController.text = '7500.00';
        transferController.selectedCurrency.value = 'USD';
        transferController.memoController.text = 'Enterprise Hardware Batch';

        final success = await transferController.executeP2PTransfer();

        expect(success, isTrue);
        expect(
          transferController.lastSubmissionQueuedForMultiSig.value,
          isTrue,
        );
        expect(fakeTransferRepo.mockTransactions, isEmpty);
        expect(
          multiSigController.approvals.length,
          equals(initialQueueLen + 1),
        );

        final created = multiSigController.approvals.first;
        expect(created.recipientName, equals('Acme Aerospace Ltd'));
        expect(created.amount, equals(7500.00));
        expect(created.isPending, isTrue);
        expect(created.primaryOfficerName, equals('Safeer Hussain (CFO)'));
      },
    );

    test(
      'Officer 1 biometric failure prevents queuing high-value transfer',
      () async {
        await transferController.loadData();
        await multiSigController.loadApprovals();
        final initialQueueLen = multiSigController.approvals.length;

        fakeBiometricBridge.shouldAuthenticate = false;
        transferController.recipientController.text = '@sterling.fx';
        transferController.amountController.text = '8200.00';
        transferController.selectedCurrency.value = 'USD';

        final success = await transferController.executeP2PTransfer();

        expect(success, isFalse);
        expect(multiSigController.approvals.length, equals(initialQueueLen));
      },
    );
  });

  group('MultiSigController Co-Sign & Rejection State Machine Tests', () {
    test('Loads seeded queue with pending and approved metrics', () async {
      await multiSigController.loadApprovals();

      expect(multiSigController.approvals.length, equals(2));
      expect(multiSigController.pendingCount, equals(1));
      expect(multiSigController.approvedCount, equals(1));
      expect(multiSigController.rejectedCount, equals(0));
      expect(multiSigController.pendingUsdVolume, closeTo(7850.0, 0.01));
    });

    test(
      'Second Officer biometric co-sign settles wire & deducts vault balance',
      () async {
        await multiSigController.loadApprovals();
        final usdWalletBefore = await fakeVaultRepo.getWalletByCurrency('USD');
        final initialUsd = usdWalletBefore!.balance;

        final pendingItem = multiSigController.approvals.firstWhere(
          (a) => a.isPending,
        );

        multiSigController.selectSecondOfficer(
          'Marcus Vance (Chief Risk Officer)',
        );
        final result = await multiSigController.coSignAndApprove(pendingItem);

        expect(result, isTrue);
        expect(multiSigController.pendingCount, equals(0));
        expect(multiSigController.approvedCount, equals(2));

        final updatedItem = multiSigController.approvals.firstWhere(
          (a) => a.id == pendingItem.id,
        );
        expect(updatedItem.isApproved, isTrue);
        expect(
          updatedItem.secondOfficerName,
          equals('Marcus Vance (Chief Risk Officer)'),
        );
        expect(updatedItem.secondOfficerBiometricToken, isNotEmpty);
        expect(updatedItem.settledTransactionId, isNotNull);

        final usdWalletAfter = await fakeVaultRepo.getWalletByCurrency('USD');
        expect(
          usdWalletAfter!.balance,
          closeTo(initialUsd - pendingItem.amount, 0.01),
        );
        expect(fakeTransferRepo.mockTransactions.length, equals(1));
      },
    );

    test('Aborts settlement when Second Officer biometric fails', () async {
      await multiSigController.loadApprovals();
      final pendingItem = multiSigController.approvals.firstWhere(
        (a) => a.isPending,
      );
      fakeBiometricBridge.shouldAuthenticate = false;

      final result = await multiSigController.coSignAndApprove(pendingItem);

      expect(result, isFalse);
      final unchanged = multiSigController.approvals.firstWhere(
        (a) => a.id == pendingItem.id,
      );
      expect(unchanged.isPending, isTrue);
      expect(fakeTransferRepo.mockTransactions, isEmpty);
    });

    test('Rejects pending transfer without deducting funds', () async {
      await multiSigController.loadApprovals();
      final usdWalletBefore = await fakeVaultRepo.getWalletByCurrency('USD');
      final initialUsd = usdWalletBefore!.balance;

      final pendingItem = multiSigController.approvals.firstWhere(
        (a) => a.isPending,
      );

      final result = await multiSigController.rejectTransfer(
        pendingItem,
        reason: 'Missing dual-verified invoice documentation',
      );

      expect(result, isTrue);
      expect(multiSigController.pendingCount, equals(0));
      expect(multiSigController.rejectedCount, equals(1));

      final rejectedItem = multiSigController.approvals.firstWhere(
        (a) => a.id == pendingItem.id,
      );
      expect(rejectedItem.isRejected, isTrue);
      expect(
        rejectedItem.rejectionReason,
        equals('Missing dual-verified invoice documentation'),
      );

      // Verify zero wallet deduction and zero settled transactions
      final usdWalletAfter = await fakeVaultRepo.getWalletByCurrency('USD');
      expect(usdWalletAfter!.balance, closeTo(initialUsd, 0.01));
      expect(fakeTransferRepo.mockTransactions, isEmpty);

      // Re-approving a rejected transfer must be blocked
      final reApprove = await multiSigController.coSignAndApprove(rejectedItem);
      expect(reApprove, isFalse);
    });

    test(
      'Filters queue accurately across Pending, Approved, Rejected, All',
      () async {
        await multiSigController.loadApprovals();
        final pendingItem = multiSigController.approvals.firstWhere(
          (a) => a.isPending,
        );
        await multiSigController.rejectTransfer(
          pendingItem,
          reason: 'Budget freeze',
        );

        multiSigController.setFilter('Pending');
        expect(multiSigController.filteredApprovals, isEmpty);

        multiSigController.setFilter('Approved');
        expect(multiSigController.filteredApprovals.length, equals(1));
        expect(
          multiSigController.filteredApprovals.every((a) => a.isApproved),
          isTrue,
        );

        multiSigController.setFilter('Rejected');
        expect(multiSigController.filteredApprovals.length, equals(1));
        expect(
          multiSigController.filteredApprovals.every((a) => a.isRejected),
          isTrue,
        );

        multiSigController.setFilter('All');
        expect(multiSigController.filteredApprovals.length, equals(2));
      },
    );
  });
}
