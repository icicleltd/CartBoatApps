import '../../core/l10n/strings.dart';
import '../../core/utils/json.dart';

/// Platform-wide reward rules from `GET /settings/public` (also embedded in
/// `GET /loyalty/me` as `rates`).
class ProgramSettings {
  const ProgramSettings({
    this.loyaltyEnabled = true,
    this.pointsPerBdt = 0.01,
    this.pointValueBdt = 1,
    this.maxRedeemPercent = 50,
    this.referralEnabled = true,
    this.referrerBonusPoints = 0,
    this.refereeBonusPoints = 0,
    this.facebookEnabled = false,
    this.facebookPoints = 0,
    this.facebookPageUrl,
  });

  final bool loyaltyEnabled;
  final double pointsPerBdt;
  final double pointValueBdt;
  final double maxRedeemPercent;
  final bool referralEnabled;
  final int referrerBonusPoints;
  final int refereeBonusPoints;
  final bool facebookEnabled;
  final int facebookPoints;
  final String? facebookPageUrl;

  /// Taka spent for each point earned, e.g. 100.
  double get takaPerPoint => pointsPerBdt <= 0 ? 0 : 1 / pointsPerBdt;

  factory ProgramSettings.fromJson(Json j) {
    final loyalty = asJson(j['loyalty']);
    final referral = asJson(j['referral']);
    final fb = asJson(j['facebook']);
    return ProgramSettings(
      loyaltyEnabled: boolOf(loyalty['enabled'], true),
      pointsPerBdt: numOf(loyalty['pointsPerBdt'], 0.01),
      pointValueBdt: numOf(loyalty['pointValueBdt'], 1),
      maxRedeemPercent: numOf(loyalty['maxRedeemPercent'], 50),
      referralEnabled: boolOf(referral['enabled'], true),
      referrerBonusPoints: intOf(referral['referrerBonusPoints']),
      refereeBonusPoints: intOf(referral['refereeBonusPoints']),
      facebookEnabled: boolOf(fb['enabled']),
      facebookPoints: intOf(fb['pointsPerApprovedProof']),
      facebookPageUrl: strOrNull(fb['pageUrl']),
    );
  }
}

class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.type,
    required this.points,
    required this.balanceAfter,
    this.note,
    this.createdAt,
  });

  final String id;

  /// earn | redeem | bonus | reversal | adjust
  final String type;
  final int points;
  final int balanceAfter;
  final String? note;
  final DateTime? createdAt;

  bool get isCredit => points > 0;

  factory LedgerEntry.fromJson(Json j) => LedgerEntry(
    id: str(j['_id']),
    type: str(j['type'], 'earn'),
    points: intOf(j['points']),
    balanceAfter: intOf(j['balanceAfter']),
    note: strOrNull(j['note']),
    createdAt: dateOf(j['createdAt']),
  );
}

class LoyaltyAccount {
  const LoyaltyAccount({
    required this.balance,
    required this.balanceValueBdt,
    required this.referralCode,
    required this.settings,
    required this.ledger,
    required this.total,
  });

  final int balance;
  final double balanceValueBdt;
  final String referralCode;
  final ProgramSettings settings;
  final List<LedgerEntry> ledger;
  final int total;

  factory LoyaltyAccount.fromJson(Json j) => LoyaltyAccount(
    balance: intOf(j['balance']),
    balanceValueBdt: numOf(j['balanceValueBdt']),
    referralCode: str(j['referralCode']),
    settings: ProgramSettings.fromJson(asJson(j['rates'])),
    ledger: asJsonList(j['ledger']).map(LedgerEntry.fromJson).toList(),
    total: intOf(j['total']),
  );
}

class ReferralEntry {
  const ReferralEntry({required this.id, required this.name, required this.status, this.joinedAt, this.rewardedAt});

  final String id;
  final String name;

  /// pending | rewarded
  final String status;
  final DateTime? joinedAt;
  final DateTime? rewardedAt;

  bool get rewarded => status == 'rewarded';

  factory ReferralEntry.fromJson(Json j) => ReferralEntry(
    id: str(j['_id']),
    name: str(j['name'], Strings.active.t('g.fallback.friend')),
    status: str(j['status'], 'pending'),
    joinedAt: dateOf(j['joinedAt']),
    rewardedAt: dateOf(j['rewardedAt']),
  );
}

class FacebookProof {
  const FacebookProof({
    required this.id,
    required this.kind,
    required this.postUrl,
    required this.status,
    this.note,
    this.pointsAwarded = 0,
    this.createdAt,
  });

  final String id;

  /// like | comment | share
  final String kind;
  final String postUrl;

  /// pending | approved | rejected
  final String status;
  final String? note;
  final int pointsAwarded;
  final DateTime? createdAt;

  factory FacebookProof.fromJson(Json j) => FacebookProof(
    id: str(j['_id']),
    kind: str(j['kind'], 'like'),
    postUrl: str(j['postUrl']),
    status: str(j['status'], 'pending'),
    note: strOrNull(j['note']),
    pointsAwarded: intOf(j['pointsAwarded']),
    createdAt: dateOf(j['createdAt']),
  );
}

/// Answer of `POST /coupons/validate`. An invalid code is a normal answer
/// (`valid: false` + message), not an error.
class CouponCheck {
  const CouponCheck({required this.valid, required this.discountAmount, required this.message, this.scope});

  final bool valid;
  final double discountAmount;
  final String message;
  final String? scope;

  factory CouponCheck.fromJson(Json j) => CouponCheck(
    valid: boolOf(j['valid']),
    discountAmount: numOf(j['discountAmount']),
    message: str(j['message']),
    scope: strOrNull(j['scope']),
  );
}
