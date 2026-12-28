import 'package:intl/intl.dart';
import 'package:pay_vault/core/crypto/cold_storage_crypto_service.dart';
import 'package:pay_vault/core/crypto/statement_seal_service.dart';
import 'package:pay_vault/core/platform/biometric_bridge.dart';
import 'package:pay_vault/core/utils/pdf_document_generator.dart';
import 'package:pay_vault/data/models/ai_message_model.dart';
import 'package:pay_vault/domain/entities/contact_entity.dart';
import 'package:pay_vault/domain/entities/crypto_asset_entity.dart';
import 'package:pay_vault/domain/entities/multisig_approval_entity.dart';
import 'package:pay_vault/domain/entities/savings_vault_entity.dart';
import 'package:pay_vault/domain/entities/statement_export_entity.dart';
import 'package:pay_vault/domain/entities/transaction_entity.dart';
import 'package:pay_vault/domain/entities/virtual_card_entity.dart';
import 'package:pay_vault/domain/entities/wallet_entity.dart';
import 'package:pay_vault/domain/repositories/ai_advisor_repository.dart';
import 'package:pay_vault/domain/repositories/card_repository.dart';
import 'package:pay_vault/domain/repositories/cold_storage_repository.dart';
import 'package:pay_vault/domain/repositories/multisig_repository.dart';
import 'package:pay_vault/domain/repositories/savings_vault_repository.dart';
import 'package:pay_vault/domain/repositories/statement_repository.dart';
import 'package:pay_vault/domain/repositories/subscription_repository.dart';
import 'package:pay_vault/domain/repositories/transfer_repository.dart';
import 'package:pay_vault/domain/repositories/vault_repository.dart';
import 'package:pay_vault/domain/entities/subscription_entity.dart';
import 'package:pay_vault/core/utils/recurring_scan_service.dart';
import 'package:pay_vault/core/utils/subscription_cancellation_notice_generator.dart';

class FakeVaultRepository implements VaultRepository {
  List<WalletEntity> mockWallets = [
    const WalletEntity(
      id: 'w_usd',
      currency: 'USD',
      balance: 10000.0,
      symbol: '\$',
      flagPath: 'assets/images/flag_usd.png',
      exchangeRateToUsd: 1.0,
    ),
    const WalletEntity(
      id: 'w_eur',
      currency: 'EUR',
      balance: 5000.0,
      symbol: '€',
      flagPath: 'assets/images/flag_eur.png',
      exchangeRateToUsd: 1.10,
    ),
    const WalletEntity(
      id: 'w_gbp',
      currency: 'GBP',
      balance: 2000.0,
      symbol: '£',
      flagPath: 'assets/images/flag_gbp.png',
      exchangeRateToUsd: 1.25,
    ),
  ];

  List<TransactionEntity> mockTransactions = [];

  @override
  Future<List<WalletEntity>> getWallets() async => List.from(mockWallets);

  @override
  Future<WalletEntity?> getWalletByCurrency(String currency) async {
    return mockWallets.where((w) => w.currency == currency).firstOrNull;
  }

  @override
  Future<void> updateWalletBalance(String currency, double newBalance) async {
    final idx = mockWallets.indexWhere((w) => w.currency == currency);
    if (idx != -1) {
      mockWallets[idx] = mockWallets[idx].copyWith(balance: newBalance);
    }
  }

  @override
  Future<void> executeCurrencyExchange({
    required String sourceCurrency,
    required String targetCurrency,
    required double sourceAmount,
    required double targetAmount,
    required double feeAmount,
  }) async {
    final srcIdx = mockWallets.indexWhere((w) => w.currency == sourceCurrency);
    final tgtIdx = mockWallets.indexWhere((w) => w.currency == targetCurrency);
    if (srcIdx == -1 || tgtIdx == -1) throw Exception('Wallet not found');

    final totalDeduction = sourceAmount + feeAmount;
    if (mockWallets[srcIdx].balance < totalDeduction) {
      throw Exception('Insufficient funds');
    }

    mockWallets[srcIdx] = mockWallets[srcIdx].copyWith(
      balance: mockWallets[srcIdx].balance - totalDeduction,
    );
    mockWallets[tgtIdx] = mockWallets[tgtIdx].copyWith(
      balance: mockWallets[tgtIdx].balance + targetAmount,
    );
  }

  @override
  Future<List<TransactionEntity>> getRecentTransactions({
    int limit = 10,
  }) async {
    return List.from(mockTransactions);
  }

  @override
  Future<void> injectMockDeposit({
    required String currency,
    required double amount,
  }) async {
    final idx = mockWallets.indexWhere((w) => w.currency == currency);
    if (idx != -1) {
      mockWallets[idx] = mockWallets[idx].copyWith(
        balance: mockWallets[idx].balance + amount,
      );
    }
  }
}

class FakeCardRepository implements CardRepository {
  List<VirtualCardEntity> mockCards = [
    const VirtualCardEntity(
      id: 'c_01',
      cardHolder: 'Safeer Hussain',
      pan: '4532891244098812',
      expiryDate: '08/29',
      cvv: '834',
      skinType: 'titanium_black',
      isFrozen: false,
      spendLimit: 5000.0,
      currentMonthSpent: 1200.0,
      isBurner: false,
      isOnlineAllowed: true,
      isAtmAllowed: true,
      nickname: 'Primary Titanium',
    ),
  ];

  @override
  Future<List<VirtualCardEntity>> getCards() async => List.from(mockCards);

  @override
  Future<VirtualCardEntity?> getCardById(String cardId) async {
    return mockCards.where((c) => c.id == cardId).firstOrNull;
  }

  @override
  Future<void> toggleCardFreeze(String cardId, bool isFrozen) async {
    final idx = mockCards.indexWhere((c) => c.id == cardId);
    if (idx != -1) {
      mockCards[idx] = mockCards[idx].copyWith(isFrozen: isFrozen);
    }
  }

  @override
  Future<void> updateSpendLimit(String cardId, double newLimit) async {
    final idx = mockCards.indexWhere((c) => c.id == cardId);
    if (idx != -1) {
      mockCards[idx] = mockCards[idx].copyWith(spendLimit: newLimit);
    }
  }

  @override
  Future<void> updateCardControls({
    required String cardId,
    required bool isOnlineAllowed,
    required bool isAtmAllowed,
  }) async {
    final idx = mockCards.indexWhere((c) => c.id == cardId);
    if (idx != -1) {
      mockCards[idx] = mockCards[idx].copyWith(
        isOnlineAllowed: isOnlineAllowed,
        isAtmAllowed: isAtmAllowed,
      );
    }
  }

  @override
  Future<VirtualCardEntity> createCard({
    required String nickname,
    required String skinType,
    required double spendLimit,
    required bool isBurner,
  }) async {
    final card = VirtualCardEntity(
      id: 'c_new_${mockCards.length + 1}',
      cardHolder: 'Safeer Hussain',
      pan: '4111222233334444',
      expiryDate: '12/30',
      cvv: '777',
      skinType: skinType,
      isFrozen: false,
      spendLimit: spendLimit,
      currentMonthSpent: 0.0,
      isBurner: isBurner,
      isOnlineAllowed: true,
      isAtmAllowed: !isBurner,
      nickname: nickname,
    );
    mockCards.add(card);
    return card;
  }
}

class FakeTransferRepository implements TransferRepository {
  List<ContactEntity> mockContacts = [
    const ContactEntity(
      id: 'cont_01',
      name: 'Sophia Vance',
      handle: '@sophia.v',
      avatarUrl: 'assets/images/avatar_user.png',
      iban: 'GB29NWBK60161331926819',
      lastTransferDate: 1700000000,
    ),
    const ContactEntity(
      id: 'cont_02',
      name: 'Liam Sterling',
      handle: '@sterling.fx',
      avatarUrl: 'assets/images/avatar_user.png',
      iban: 'US89PBUS10293847561029',
      lastTransferDate: 1700000000,
    ),
  ];

  List<TransactionEntity> mockTransactions = [];

  @override
  Future<List<ContactEntity>> getContacts() async => List.from(mockContacts);

  @override
  Future<ContactEntity> addContact({
    required String name,
    required String handle,
    required String iban,
  }) async {
    final c = ContactEntity(
      id: 'cont_${mockContacts.length + 1}',
      name: name,
      handle: handle,
      avatarUrl: 'assets/images/avatar_user.png',
      iban: iban,
      lastTransferDate: DateTime.now().millisecondsSinceEpoch,
    );
    mockContacts.add(c);
    return c;
  }

  @override
  Future<TransactionEntity> executeP2PTransfer({
    required String recipientName,
    required String recipientHandle,
    required String currency,
    required double amount,
    required String memo,
    required String biometricAuthToken,
  }) async {
    final tx = TransactionEntity(
      id: 'tx_${mockTransactions.length + 1}',
      title: 'Transfer to $recipientName',
      subtitle: memo,
      amount: amount,
      currency: currency,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      category: 'Shopping',
      status: 'Completed',
      type: 'debit',
      referenceId: 'REF-P2P-${mockTransactions.length + 1}',
    );
    mockTransactions.add(tx);
    return tx;
  }

  @override
  Future<List<TransactionEntity>> getTransactions({
    String? category,
    String? searchQuery,
  }) async {
    return List.from(mockTransactions);
  }
}

class FakeAiAdvisorRepository implements AiAdvisorRepository {
  List<AiMessageModel> mockMessages = [
    AiMessageModel(
      id: 'm_01',
      text: 'AI Copilot initialized.',
      isUser: false,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      category: 'General',
    ),
  ];

  @override
  Future<List<AiMessageModel>> getChatHistory() async =>
      List.from(mockMessages);

  @override
  Future<void> saveMessage(AiMessageModel message) async {
    mockMessages.add(message);
  }

  @override
  Stream<String> streamAiAdvice({
    required String prompt,
    required double totalNetWorthUsd,
    required double monthlyBurnRate,
    required String topCategory,
  }) async* {
    yield 'Advisory: ';
    yield 'Optimal ';
    yield 'portfolio ';
    yield 'allocation.';
  }

  @override
  Future<void> clearHistory() async {
    mockMessages.clear();
    mockMessages.add(
      AiMessageModel(
        id: 'm_reset',
        text: 'AI Financial Copilot history reset.',
        isUser: false,
        timestamp: DateTime.now().millisecondsSinceEpoch,
        category: 'General',
      ),
    );
  }
}

class FakeBiometricBridge extends BiometricBridge {
  bool shouldAuthenticate = true;

  FakeBiometricBridge(super.prefs);

  @override
  Future<BiometricAuthResult> authenticate({
    String reason = 'Authorize PayVault Secure Transaction',
    String title = 'Biometric Vault Verification',
  }) async {
    if (!shouldAuthenticate) {
      return const BiometricAuthResult(
        authenticated: false,
        token: '',
        timestamp: 1700000000,
        biometricType: 'FakeEnclaveBiometric',
        signature: '',
        errorMessage: 'Biometric authentication cancelled by officer',
      );
    }

    return const BiometricAuthResult(
      authenticated: true,
      token: 'PV-SEC-ENCLAVE-TEST-TOKEN',
      timestamp: 1700000000,
      biometricType: 'FakeEnclaveBiometric',
      signature: 'TEST-SIGNATURE',
    );
  }
}

class FakeSavingsVaultRepository implements SavingsVaultRepository {
  SavingsVaultEntity mockVault = const SavingsVaultEntity(
    id: 'sv_spare_change',
    name: 'High-Yield Spare Change Vault',
    currency: 'USD',
    balance: 348.65,
    apy: 4.5,
    isRoundupEnabled: true,
    roundupMultiplier: 1,
    totalRoundupsCount: 24,
    totalSaved: 348.65,
    lastRoundupTimestamp: 1700000000,
  );

  @override
  Future<SavingsVaultEntity> getSavingsVault() async => mockVault;

  @override
  Future<SavingsVaultEntity> updateRoundupSettings({
    required bool isEnabled,
    required int multiplier,
  }) async {
    mockVault = mockVault.copyWith(
      isRoundupEnabled: isEnabled,
      roundupMultiplier: multiplier,
    );
    return mockVault;
  }

  @override
  Future<void> executeRoundupTransfer({
    required String sourceCurrency,
    required double roundupAmount,
    required String originalTxId,
  }) async {
    mockVault = mockVault.copyWith(
      balance: mockVault.balance + roundupAmount,
      totalSaved: mockVault.totalSaved + roundupAmount,
      totalRoundupsCount: mockVault.totalRoundupsCount + 1,
      lastRoundupTimestamp: DateTime.now().millisecondsSinceEpoch,
    );
  }

  @override
  Future<void> withdrawToWallet({
    required double amount,
    required String targetCurrency,
  }) async {
    if (mockVault.balance < amount) {
      throw Exception('Insufficient funds in savings vault');
    }
    mockVault = mockVault.copyWith(balance: mockVault.balance - amount);
  }

  @override
  Future<void> depositToSavings({
    required double amount,
    required String sourceCurrency,
  }) async {
    mockVault = mockVault.copyWith(
      balance: mockVault.balance + amount,
      totalSaved: mockVault.totalSaved + amount,
    );
  }
}

class FakeStatementRepository implements StatementRepository {
  List<StatementExportEntity> generatedStatements = [];

  @override
  Future<StatementExportEntity> generateStatement({
    required DateTime periodMonth,
    String currency = 'USD',
  }) async {
    final now = DateTime.now();
    final statementId =
        'PV-STMT-${periodMonth.year}${periodMonth.month.toString().padLeft(2, '0')}-TEST1234';
    final period = DateFormat('MMMM yyyy').format(periodMonth);

    final mockTxs = [
      TransactionEntity(
        id: 'tx_test_01',
        title: 'Executive Wire Settlement',
        subtitle: 'Consulting Retainer',
        amount: 5000.0,
        currency: currency,
        timestamp: now.millisecondsSinceEpoch,
        category: 'Salary',
        status: 'Completed',
        type: 'credit',
        referenceId: 'REF-TEST-01',
      ),
      TransactionEntity(
        id: 'tx_test_02',
        title: 'Cloud Infrastructure Ops',
        subtitle: 'Monthly compute clusters',
        amount: 850.0,
        currency: currency,
        timestamp: now.millisecondsSinceEpoch,
        category: 'Tech/Cloud',
        status: 'Completed',
        type: 'debit',
        referenceId: 'REF-TEST-02',
      ),
    ];

    const openingBalance = 10000.0;
    const totalCredits = 5000.0;
    const totalDebits = 850.0;
    const closingBalance = openingBalance + totalCredits - totalDebits;

    final payloadHash = StatementSealService.generatePayloadHash(
      statementId: statementId,
      accountHolder: 'Safeer Hussain',
      accountNumber: 'GB29NWBK60161331926819',
      period: period,
      openingBalance: openingBalance,
      closingBalance: closingBalance,
      totalDebits: totalDebits,
      totalCredits: totalCredits,
      transactionCount: mockTxs.length,
      generatedAtTimestamp: now.millisecondsSinceEpoch,
    );

    final digitalSignature = StatementSealService.generateDigitalSignature(
      payloadHash: payloadHash,
    );

    final verificationQrPayload = StatementSealService.generateVerificationUri(
      statementId: statementId,
      digitalSignature: digitalSignature,
      payloadHash: payloadHash,
      generatedAtTimestamp: now.millisecondsSinceEpoch,
    );

    var statement = StatementExportEntity(
      id: statementId,
      period: period,
      generatedAt: now,
      accountHolder: 'Safeer Hussain',
      accountNumber: 'GB29NWBK60161331926819',
      currency: currency,
      openingBalance: openingBalance,
      closingBalance: closingBalance,
      totalDebits: totalDebits,
      totalCredits: totalCredits,
      transactions: mockTxs,
      payloadHash: payloadHash,
      digitalSignature: digitalSignature,
      verificationQrPayload: verificationQrPayload,
      sealWatermark: 'PAYVAULT HARDWARE KEYSTORE CRYPTOGRAPHICALLY CERTIFIED',
      pdfBytes: const [],
    );

    final pdfBytes = PdfDocumentGenerator.generateStatementPdf(statement);
    statement = statement.copyWith(pdfBytes: pdfBytes);
    generatedStatements.add(statement);
    return statement;
  }

  @override
  Future<bool> verifyStatementIntegrity({
    required String statementId,
    required String digitalSignature,
    required String payloadHash,
  }) async {
    return StatementSealService.verifySignature(
      payloadHash: payloadHash,
      digitalSignature: digitalSignature,
    );
  }

  @override
  Future<String> saveStatementPdf(StatementExportEntity statement) async {
    return '/mock/storage/documents/${statement.id}.pdf';
  }
}

class FakeSubscriptionRepository implements SubscriptionRepository {
  List<SubscriptionEntity> mockSubscriptions = [
    SubscriptionEntity(
      id: 'sub_aws',
      merchantName: 'Amazon Web Services',
      category: 'Cloud Infrastructure',
      amount: 428.50,
      currency: 'USD',
      billingCycle: BillingCycle.monthly,
      status: SubscriptionStatus.active,
      paymentMethod: 'Executive Titanium Vault (••8812)',
      nextBillingDate: DateTime.now().add(const Duration(days: 14)),
      detectedFrequencyDays: 30,
      vendorEmail: 'billing@aws.amazon.com',
      accountReference: 'PV-AWS-9021',
    ),
    SubscriptionEntity(
      id: 'sub_bloomberg',
      merchantName: 'Bloomberg Professional',
      category: 'Financial Intelligence',
      amount: 2400.00,
      currency: 'USD',
      billingCycle: BillingCycle.monthly,
      status: SubscriptionStatus.active,
      paymentMethod: 'Executive Titanium Vault (••8812)',
      nextBillingDate: DateTime.now().add(const Duration(days: 8)),
      detectedFrequencyDays: 30,
      vendorEmail: 'billing@bloomberg.com',
      accountReference: 'PV-BLM-1102',
    ),
    SubscriptionEntity(
      id: 'sub_github',
      merchantName: 'GitHub Enterprise',
      category: 'Developer Tools',
      amount: 21.00,
      currency: 'USD',
      billingCycle: BillingCycle.monthly,
      status: SubscriptionStatus.active,
      paymentMethod: 'Cyber Cloud Ops (••1254)',
      nextBillingDate: DateTime.now().add(const Duration(days: 22)),
      detectedFrequencyDays: 30,
      vendorEmail: 'support@github.com',
      accountReference: 'PV-GH-4410',
    ),
    SubscriptionEntity(
      id: 'sub_openai',
      merchantName: 'OpenAI ChatGPT Plus',
      category: 'AI Services',
      amount: 20.00,
      currency: 'USD',
      billingCycle: BillingCycle.monthly,
      status: SubscriptionStatus.frozen,
      paymentMethod: 'Cyber Cloud Ops (••1254)',
      nextBillingDate: DateTime.now().add(const Duration(days: 25)),
      detectedFrequencyDays: 30,
      vendorEmail: 'ar@openai.com',
      accountReference: 'PV-OAI-3019',
    ),
  ];

  @override
  Future<List<SubscriptionEntity>> getSubscriptions() async {
    return List.from(mockSubscriptions);
  }

  @override
  Future<List<SubscriptionEntity>> scanRecurringCharges({
    List<TransactionEntity>? transactions,
  }) async {
    final discovered = RecurringScanService.scanTransactions(
      transactions ?? [],
      existingSubscriptions: mockSubscriptions,
    );
    mockSubscriptions.addAll(discovered);
    return List.from(mockSubscriptions);
  }

  @override
  Future<SubscriptionEntity> freezeSubscription(String id) async {
    final idx = mockSubscriptions.indexWhere((s) => s.id == id);
    if (idx == -1) throw Exception('Subscription not found: $id');
    final updated = mockSubscriptions[idx].copyWith(
      status: SubscriptionStatus.frozen,
    );
    mockSubscriptions[idx] = updated;
    return updated;
  }

  @override
  Future<SubscriptionEntity> unfreezeSubscription(String id) async {
    final idx = mockSubscriptions.indexWhere((s) => s.id == id);
    if (idx == -1) throw Exception('Subscription not found: $id');
    final updated = mockSubscriptions[idx].copyWith(
      status: SubscriptionStatus.active,
    );
    mockSubscriptions[idx] = updated;
    return updated;
  }

  @override
  Future<SubscriptionEntity> cancelSubscription(
    String id, {
    String? reason,
    String? customNotice,
  }) async {
    final idx = mockSubscriptions.indexWhere((s) => s.id == id);
    if (idx == -1) throw Exception('Subscription not found: $id');
    final current = mockSubscriptions[idx];
    final notice =
        customNotice ??
        generateCancellationNotice(
          current,
          userName: 'Safeer Hussain',
          userEmail: 'bcsm-s20-033@superior.edu.pk',
          reason: reason,
        );
    final updated = current.copyWith(
      status: SubscriptionStatus.cancelled,
      cancellationNotice: notice,
      cancellationReason: reason,
    );
    mockSubscriptions[idx] = updated;
    return updated;
  }

  @override
  Future<SubscriptionEntity> addSubscription(
    SubscriptionEntity subscription,
  ) async {
    mockSubscriptions.add(subscription);
    return subscription;
  }

  @override
  String generateCancellationNotice(
    SubscriptionEntity subscription, {
    required String userName,
    required String userEmail,
    String? reason,
  }) {
    return SubscriptionCancellationNoticeGenerator.generateNotice(
      subscription: subscription,
      userName: userName,
      userEmail: userEmail,
      reason: reason,
    );
  }
}

class FakeMultiSigRepository implements MultiSigRepository {
  final FakeVaultRepository? _vaultRepo;
  final FakeTransferRepository? _transferRepo;

  FakeMultiSigRepository([this._vaultRepo, this._transferRepo]);

  List<MultiSigApprovalEntity> mockApprovals = [
    MultiSigApprovalEntity(
      id: 'msig_01',
      recipientName: 'Meridian Semiconductor Corp',
      recipientHandle: 'DE89370400440532013000',
      currency: 'USD',
      amount: 7850.00,
      usdEquivalent: 7850.00,
      memo: 'Q4 ASIC Hardware Treasury Settlement',
      primaryOfficerName: 'Safeer Hussain (CFO)',
      primaryBiometricToken: 'PV-SEC-ENCLAVE-9821A',
      status: MultiSigApprovalStatus.pendingSecondOfficer,
      createdAt: DateTime.now()
          .subtract(const Duration(hours: 2))
          .millisecondsSinceEpoch,
    ),
    MultiSigApprovalEntity(
      id: 'msig_02',
      recipientName: 'Stripe Atlas Corporate Treasury',
      recipientHandle: 'US89PBUS10293847561029',
      currency: 'USD',
      amount: 12400.00,
      usdEquivalent: 12400.00,
      memo: 'International Payroll Clearing Reserve',
      primaryOfficerName: 'Safeer Hussain (CFO)',
      primaryBiometricToken: 'PV-SEC-ENCLAVE-7712B',
      secondOfficerName: 'Elena Rostova (Treasury Director)',
      secondOfficerBiometricToken: 'PV-SEC-ENCLAVE-4409C',
      secondOfficerSignature: 'SHA256withRSA:DualAuthVerified:88A1',
      status: MultiSigApprovalStatus.approvedAndSettled,
      createdAt: DateTime.now()
          .subtract(const Duration(days: 2))
          .millisecondsSinceEpoch,
      resolvedAt: DateTime.now()
          .subtract(const Duration(days: 1))
          .millisecondsSinceEpoch,
      settledTransactionId: 'tx_msig_02',
    ),
  ];

  @override
  Future<List<MultiSigApprovalEntity>> getApprovalQueue() async {
    return List.from(mockApprovals);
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
    final entity = MultiSigApprovalEntity(
      id: 'msig_${mockApprovals.length + 1}',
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
    mockApprovals.insert(0, entity);
    return entity;
  }

  @override
  Future<MultiSigApprovalEntity> approveAndSettleBySecondOfficer({
    required String approvalId,
    required String secondOfficerName,
    required String secondOfficerBiometricToken,
    required String secondOfficerSignature,
  }) async {
    final idx = mockApprovals.indexWhere((a) => a.id == approvalId);
    if (idx == -1) {
      throw Exception('Multi-Sig approval not found: $approvalId');
    }
    final current = mockApprovals[idx];
    if (!current.isPending) {
      throw Exception('Multi-Sig approval already resolved');
    }

    if (_vaultRepo != null) {
      final wallet = await _vaultRepo.getWalletByCurrency(current.currency);
      if (wallet == null || wallet.balance < current.amount) {
        throw Exception('Insufficient balance in ${current.currency} vault');
      }
      await _vaultRepo.updateWalletBalance(
        current.currency,
        wallet.balance - current.amount,
      );
    }

    final txId = 'tx_msig_${DateTime.now().microsecondsSinceEpoch}';
    if (_transferRepo != null) {
      _transferRepo.mockTransactions.insert(
        0,
        TransactionEntity(
          id: txId,
          title: 'Multi-Sig Wire: ${current.recipientName}',
          subtitle: '${current.memo} • Co-signed by $secondOfficerName',
          amount: current.amount,
          currency: current.currency,
          timestamp: DateTime.now().millisecondsSinceEpoch,
          category: 'Investment',
          status: 'Completed',
          type: 'debit',
          referenceId: 'MSIG-TEST',
        ),
      );
    }

    final updated = current.copyWith(
      secondOfficerName: secondOfficerName,
      secondOfficerBiometricToken: secondOfficerBiometricToken,
      secondOfficerSignature: secondOfficerSignature,
      status: MultiSigApprovalStatus.approvedAndSettled,
      resolvedAt: DateTime.now().millisecondsSinceEpoch,
      settledTransactionId: txId,
    );
    mockApprovals[idx] = updated;
    return updated;
  }

  @override
  Future<MultiSigApprovalEntity> rejectApproval({
    required String approvalId,
    required String secondOfficerName,
    required String reason,
  }) async {
    final idx = mockApprovals.indexWhere((a) => a.id == approvalId);
    if (idx == -1) {
      throw Exception('Multi-Sig approval not found: $approvalId');
    }
    final current = mockApprovals[idx];
    if (!current.isPending) {
      throw Exception('Multi-Sig approval already resolved');
    }
    final updated = current.copyWith(
      secondOfficerName: secondOfficerName,
      rejectionReason: reason,
      status: MultiSigApprovalStatus.rejected,
      resolvedAt: DateTime.now().millisecondsSinceEpoch,
    );
    mockApprovals[idx] = updated;
    return updated;
  }
}

class FakeColdStorageRepository implements ColdStorageRepository {
  late List<CryptoAssetEntity> mockAssets;
  late List<ColdStorageSignatureEntity> mockSignatures;
  int _syncCount = 0;

  FakeColdStorageRepository() {
    final btcKey = ColdStorageCryptoService.derivePublicKey(
      symbol: 'BTC',
      derivationPath: "m/84'/0'/0'/0/0",
    );
    final ethKey = ColdStorageCryptoService.derivePublicKey(
      symbol: 'ETH',
      derivationPath: "m/44'/60'/0'/0/0",
    );
    final usdcKey = ColdStorageCryptoService.derivePublicKey(
      symbol: 'USDC',
      derivationPath: "m/44'/60'/0'/0/1",
    );
    const seedTs = 1700000000000;

    mockAssets = [
      CryptoAssetEntity(
        id: 'cs_btc',
        symbol: 'BTC',
        name: 'Bitcoin',
        network: 'Bitcoin Mainnet (SegWit)',
        derivationPath: btcKey.derivationPath,
        extendedPublicKey: btcKey.extendedPublicKey,
        depositAddress: btcKey.depositAddress,
        balance: 1.5,
        priceUsd: 90000.0,
        change24hPercent: 2.5,
        lastSyncedAt: seedTs,
      ),
      CryptoAssetEntity(
        id: 'cs_eth',
        symbol: 'ETH',
        name: 'Ethereum',
        network: 'Ethereum Mainnet (ERC-20)',
        derivationPath: ethKey.derivationPath,
        extendedPublicKey: ethKey.extendedPublicKey,
        depositAddress: ethKey.depositAddress,
        balance: 10.0,
        priceUsd: 3000.0,
        change24hPercent: 1.2,
        lastSyncedAt: seedTs,
      ),
      CryptoAssetEntity(
        id: 'cs_usdc',
        symbol: 'USDC',
        name: 'USD Coin',
        network: 'Ethereum / Base Reserve',
        derivationPath: usdcKey.derivationPath,
        extendedPublicKey: usdcKey.extendedPublicKey,
        depositAddress: usdcKey.depositAddress,
        balance: 25000.0,
        priceUsd: 1.0,
        change24hPercent: 0.01,
        lastSyncedAt: seedTs,
      ),
    ];

    final digest = ColdStorageCryptoService.computePayloadDigest(
      'Seed cold vault attestation',
    );
    final signed = ColdStorageCryptoService.signAirGappedPayload(
      assetSymbol: 'BTC',
      derivationPath: btcKey.derivationPath,
      publicKey: btcKey.extendedPublicKey,
      payloadDigest: digest,
      enclaveAuthToken: 'PV-SEED-TOKEN',
      signedAtEpochMs: seedTs,
    );

    mockSignatures = [
      ColdStorageSignatureEntity(
        id: 'csig_seed',
        assetSymbol: 'BTC',
        derivationPath: btcKey.derivationPath,
        publicKey: btcKey.extendedPublicKey,
        payloadDigest: digest,
        offlineSignature: signed.signature,
        airGapQrPayload: signed.qrPayload,
        signedAt: seedTs,
        payloadType: SigningPayloadType.addressOwnership,
        memo: 'Seed cold vault attestation',
      ),
    ];
  }

  @override
  Future<List<CryptoAssetEntity>> getTrackedAssets() async {
    return List.from(mockAssets);
  }

  @override
  Future<List<CryptoAssetEntity>> syncReadOnlyBalances() async {
    _syncCount++;
    final factor = _syncCount.isOdd ? 1.01 : 0.99;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    mockAssets = mockAssets.map((a) {
      return a.copyWith(
        priceUsd: a.symbol == 'USDC'
            ? 1.0
            : double.parse((a.priceUsd * factor).toStringAsFixed(2)),
        lastSyncedAt: nowMs,
      );
    }).toList();
    return List.from(mockAssets);
  }

  @override
  Future<CryptoAssetEntity> deriveNextPublicKey(String assetId) async {
    final idx = mockAssets.indexWhere((a) => a.id == assetId);
    if (idx == -1) {
      throw Exception('Asset not found: $assetId');
    }
    final current = mockAssets[idx];
    final nextPath = ColdStorageCryptoService.incrementDerivationPath(
      current.derivationPath,
    );
    final key = ColdStorageCryptoService.derivePublicKey(
      symbol: current.symbol,
      derivationPath: nextPath,
    );
    final updated = current.copyWith(
      derivationPath: key.derivationPath,
      extendedPublicKey: key.extendedPublicKey,
      depositAddress: key.depositAddress,
      lastSyncedAt: DateTime.now().millisecondsSinceEpoch,
    );
    mockAssets[idx] = updated;
    return updated;
  }

  @override
  Future<ColdStorageSignatureEntity> signPayloadOffline({
    required String assetId,
    required String payloadText,
    required SigningPayloadType payloadType,
    required String enclaveAuthToken,
  }) async {
    final asset = mockAssets.firstWhere((a) => a.id == assetId);
    final digest = ColdStorageCryptoService.computePayloadDigest(payloadText);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final signed = ColdStorageCryptoService.signAirGappedPayload(
      assetSymbol: asset.symbol,
      derivationPath: asset.derivationPath,
      publicKey: asset.extendedPublicKey,
      payloadDigest: digest,
      enclaveAuthToken: enclaveAuthToken,
      signedAtEpochMs: nowMs,
    );
    final entity = ColdStorageSignatureEntity(
      id: 'csig_${mockSignatures.length + 1}',
      assetSymbol: asset.symbol,
      derivationPath: asset.derivationPath,
      publicKey: asset.extendedPublicKey,
      payloadDigest: digest,
      offlineSignature: signed.signature,
      airGapQrPayload: signed.qrPayload,
      signedAt: nowMs,
      payloadType: payloadType,
      memo: payloadText.trim(),
    );
    mockSignatures.insert(0, entity);
    return entity;
  }

  @override
  Future<List<ColdStorageSignatureEntity>> getSignatureHistory() async {
    return List.from(mockSignatures);
  }
}
