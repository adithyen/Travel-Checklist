import 'dart:math' as math;

/// Pure domain representation of an inventory item's quantities.
class InventoryQuantities {
  const InventoryQuantities({
    required this.plannedQty,
    required this.packedOutboundQty,
    required this.acquiredQty,
    required this.consumedQty,
    required this.discardedQty,
    required this.giftedQty,
    required this.leftBehindQty,
    required this.returnedToOwnerQty,
    required this.lostQty,
    required this.damagedQty,
    required this.lentQty,
    required this.packedReturnQty,
    required this.verifiedHomeQty,
    required this.source,
    required this.returnRequirement,
  });

  final double plannedQty;
  final double packedOutboundQty;
  final double acquiredQty;
  final double consumedQty;
  final double discardedQty;
  final double giftedQty;
  final double leftBehindQty;
  final double returnedToOwnerQty;
  final double lostQty;
  final double damagedQty;
  final double lentQty;
  final double packedReturnQty;
  final double verifiedHomeQty;
  final String source;
  final String returnRequirement;

  /// Total physical units confirmed in the travel inventory (outbound packed + acquired on the go).
  double get totalAcquiredInventory => _round(packedOutboundQty + acquiredQty);

  /// Total units permanently removed from the user's travel custody.
  double get disposedOrGoneQty => _round(
        consumedQty +
            discardedQty +
            giftedQty +
            leftBehindQty +
            returnedToOwnerQty,
      );

  /// Currently physically available active inventory (excludes lost and permanently gone).
  double get availableActiveQty => _round(
        math.max(0.0, totalAcquiredInventory - disposedOrGoneQty - lostQty),
      );

  /// Units currently available in hand (excluding temporarily lent out).
  double get inHandQty => _round(math.max(0.0, availableActiveQty - lentQty));

  /// Eligible return pool (includes lost items so missing items stay flagged until resolved).
  double get returnEligiblePool =>
      _round(math.max(0.0, totalAcquiredInventory - disposedOrGoneQty));

  /// Whether this item is required or optional to bring back home.
  bool get shouldReturn => returnRequirement != 'not_required';

  /// Quantity expected on the Return Checklist (active available units when return is required/optional).
  double get returnChecklistQty => shouldReturn ? availableActiveQty : 0.0;

  /// Quantity remaining to be packed for the return journey.
  double get remainingToPackReturn =>
      _round(math.max(0.0, returnChecklistQty - packedReturnQty));

  /// Quantity remaining to be verified after arriving home.
  double get remainingToVerifyHome =>
      _round(math.max(0.0, returnChecklistQty - verifiedHomeQty));

  /// Outbound packing remaining quantity (for home-sourced items).
  double get remainingToPackOutbound =>
      source == 'home' ? _round(math.max(0.0, plannedQty - packedOutboundQty)) : 0.0;

  bool get isOutboundFullyPacked =>
      source == 'home' && plannedQty > 0 && packedOutboundQty >= plannedQty - 1e-6;

  bool get isOutboundPartiallyPacked =>
      source == 'home' && packedOutboundQty > 1e-6 && packedOutboundQty < plannedQty - 1e-6;

  bool get isReturnFullyPacked =>
      returnChecklistQty > 0 && packedReturnQty >= returnChecklistQty - 1e-6;

  bool get isReturnPartiallyPacked =>
      returnChecklistQty > 0 &&
      packedReturnQty > 1e-6 &&
      packedReturnQty < returnChecklistQty - 1e-6;

  bool get isVerifiedHomeComplete =>
      returnChecklistQty > 0 && verifiedHomeQty >= returnChecklistQty - 1e-6;

  /// True once all active travel inventory has been consumed, discarded, gifted,
  /// returned to owner, or intentionally left behind, with nothing lost or lent.
  bool get isFullyDepletedInactive =>
      totalAcquiredInventory > 1e-6 &&
      availableActiveQty <= 1e-6 &&
      lostQty <= 1e-6 &&
      lentQty <= 1e-6;

  bool get hasUnresolvedObligations => lostQty > 1e-6 || lentQty > 1e-6;

  /// Lifecycle summary badge label.
  String get lifecycleStatusLabel {
    if (isVerifiedHomeComplete) return 'Returned home';
    if (isReturnFullyPacked) return 'Packed for return';
    if (isReturnPartiallyPacked) return 'Partially packed for return';
    if (isFullyDepletedInactive) {
      if (consumedQty > 0 && discardedQty == 0 && giftedQty == 0) return 'Consumed';
      if (discardedQty > 0 && consumedQty == 0) return 'Discarded';
      if (returnedToOwnerQty > 0) return 'Returned to owner';
      if (giftedQty > 0) return 'Gifted';
      if (leftBehindQty > 0) return 'Left behind';
      return 'Cleared';
    }
    if (lostQty > 1e-6 && availableActiveQty <= 1e-6) return 'Lost';
    if (lostQty > 1e-6) return 'Partially lost';
    if (lentQty > 1e-6) return 'Lent out';
    if (source == 'borrowed' && totalAcquiredInventory > 0) return 'Borrowed';
    if (source != 'home' && acquiredQty > 0) return 'Acquired';
    if (isOutboundFullyPacked) return 'Packed';
    if (isOutboundPartiallyPacked) return 'Partially packed';
    if (plannedQty > 0 && packedOutboundQty <= 1e-6) return 'To pack';
    return 'Active';
  }

  static double _round(double value) => (value * 1000).roundToDouble() / 1000.0;
}

class InventoryValidationResult {
  const InventoryValidationResult.ok()
      : isValid = true,
        errorMessage = null;
  const InventoryValidationResult.error(this.errorMessage) : isValid = false;

  final bool isValid;
  final String? errorMessage;
}

class InventoryValidator {
  static InventoryValidationResult validateDisposition({
    required InventoryQuantities current,
    required String action,
    required double delta,
  }) {
    if (delta <= 0) {
      return const InventoryValidationResult.error('Quantity must be greater than zero.');
    }

    switch (action) {
      case 'consumed':
      case 'discarded':
      case 'gifted':
      case 'left_behind':
      case 'returned_to_owner':
      case 'lost':
        if (delta > current.inHandQty + 1e-6) {
          return InventoryValidationResult.error(
            'Cannot mark ${formatQty(delta)} as $action when only ${formatQty(current.inHandQty)} is available.',
          );
        }
        return const InventoryValidationResult.ok();
      case 'lent':
        if (delta > current.inHandQty + 1e-6) {
          return InventoryValidationResult.error(
            'Cannot lend ${formatQty(delta)} when only ${formatQty(current.inHandQty)} is in hand.',
          );
        }
        return const InventoryValidationResult.ok();
      case 'recovered':
        if (delta > current.lostQty + 1e-6) {
          return InventoryValidationResult.error(
            'Only ${formatQty(current.lostQty)} is currently marked lost.',
          );
        }
        return const InventoryValidationResult.ok();
      case 'recovered_from_borrower':
        if (delta > current.lentQty + 1e-6) {
          return InventoryValidationResult.error(
            'Only ${formatQty(current.lentQty)} is currently lent out.',
          );
        }
        return const InventoryValidationResult.ok();
      case 'damaged':
        if (delta > current.availableActiveQty + 1e-6) {
          return InventoryValidationResult.error(
            'Cannot mark more than available quantity as damaged.',
          );
        }
        return const InventoryValidationResult.ok();
      default:
        return const InventoryValidationResult.ok();
    }
  }
}

String formatQty(double value, [String? unit]) {
  final rounded = (value * 1000).round() / 1000.0;
  final numStr = (rounded - rounded.truncateToDouble()).abs() < 1e-6
      ? rounded.toInt().toString()
      : rounded.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  if (unit == null || unit.isEmpty) return numStr;
  return '$numStr $unit';
}
