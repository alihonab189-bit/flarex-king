import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/media_picker.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/demo/demo_data.dart';
import '../../data/demo/demo_social.dart';
import '../../data/services/rz_mesh.dart';
import '../../data/services/rz_sync.dart';
import '../../widgets/gradient_button.dart';
import '../../providers/auth_providers.dart';
import '../../models/message_model.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/rz_media.dart';

/// Marketplace — buy & sell within FLAREX KING. Category filter, listing grid,
/// item detail sheet with seller card, safe-payment tips and a sell form.
final marketVersionProvider = StateProvider<int>((ref) => 0);

final marketFilterProvider =
    StateProvider<String>((ref) => 'All');

/// REAL marketplace search query.
final marketSearchProvider = StateProvider<String>((ref) => '');

/// Favorited (hearted) listing ids — persisted to SharedPreferences.
final marketFavoritesProvider =
    StateNotifierProvider<MarketFavoritesNotifier, Set<String>>(
        MarketFavoritesNotifier.new);

/// Listing ids the owner marked as SOLD — persisted ('rz_market_sold').
final marketSoldProvider =
    StateNotifierProvider<MarketSoldNotifier, Set<String>>(
        MarketSoldNotifier.new);

/// Special filter value for the Favorites chip.
const String kMarketFavoritesFilter = '__favorites__';

class MarketSoldNotifier extends StateNotifier<Set<String>> {
  static const _key = 'rz_market_sold';
  MarketSoldNotifier(ref) : super({}) {
    _restore();
  }
  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      state = (p.getStringList(_key) ?? []).toSet();
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_key, state.toList());
    } catch (_) {}
  }

  void toggle(String id) {
    final next = {...state};
    if (next.contains(id)) {
      next.remove(id);
    } else {
      next.add(id);
    }
    state = next;
    _persist();
  }
}

class MarketFavoritesNotifier extends StateNotifier<Set<String>> {
  static const _key = 'rz_market_favs';
  MarketFavoritesNotifier(ref) : super({}) {
    _restore();
  }
  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      state = (p.getStringList(_key) ?? []).toSet();
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_key, state.toList());
    } catch (_) {}
  }

  void toggle(String id) {
    final next = {...state};
    if (next.contains(id)) {
      next.remove(id);
    } else {
      next.add(id);
    }
    state = next;
    _persist();
  }
}

class MarketplaceScreen extends ConsumerWidget {
  const MarketplaceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(marketVersionProvider); // rebuild when user publishes
    // v4.6.2 CROSS-USER VISIBILITY: mesh listings used to land in
    // cloudMarketItems with NO rebuild signal — other users' products
    // showed up only after you published something yourself or changed
    // a filter. The dataset version makes remote listings appear the
    // moment the network delivers them.
    ref.watch(usersVersionProvider);
    final filter = ref.watch(marketFilterProvider);
    final query = ref.watch(marketSearchProvider).trim().toLowerCase();
    final favs = ref.watch(marketFavoritesProvider);
    final all = [
      ...DemoData.I.userMarketItems,
      // REAL network listings — every FLAREX user's published items,
      // synced live from the mesh. v4.4.0 FIX: the same listing appeared
      // TWICE for the seller (local copy + mesh-merged copy) — deduped.
      ...DemoData.I.cloudMarketItems.where(
          (m) => !DemoData.I.userMarketItems.any((x) => x.id == m.id)),
    ];
    final items = filter == kMarketFavoritesFilter
        ? all.where((m) => favs.contains(m.id)).toList()
        : filter == 'All'
            ? all
            : all.where((m) => m.category == filter).toList();
    final visibleItems = query.isEmpty
        ? items
        : items
            .where((m) =>
                m.title.toLowerCase().contains(query) ||
                m.description.toLowerCase().contains(query) ||
                m.category.toLowerCase().contains(query))
            .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Marketplace'),
        actions: [
          IconButton(
            icon: const Icon(Icons.storefront_outlined,
                color: RzColors.accent, size: 24),
            onPressed: () => _sellSheet(context),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'sell',
        onPressed: () => _sellSheet(context),
        backgroundColor: RzColors.brandPink,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Sell',
            style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Search + category chips
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: RzColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: RzColors.stroke),
              ),
              child: Row(
                children: [
                  const Icon(Icons.search_rounded,
                      size: 19, color: RzColors.textTertiary),
                  const SizedBox(width: 9),
                  Expanded(
                    child: TextField(
                      onChanged: (v) => ref
                          .read(marketSearchProvider.notifier)
                          .state = v,
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 13,
                          color: RzColors.textPrimary),
                      decoration: const InputDecoration(
                        hintText: 'Search items near you',
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              // +1 for the leading Favorites chip.
              itemCount: DemoSocial.marketCategories.length + 1,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                if (i == 0) {
                  final active = filter == kMarketFavoritesFilter;
                  return GestureDetector(
                    onTap: () => ref
                        .read(marketFilterProvider.notifier)
                        .state = kMarketFavoritesFilter,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: active ? RzColors.brandGradient : null,
                        color: active ? null : RzColors.surface,
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(
                            color: active
                                ? Colors.transparent
                                : RzColors.stroke),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                              active
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              size: 12,
                              color: active
                                  ? Colors.white
                                  : RzColors.brandPink),
                          const SizedBox(width: 5),
                          Text('Favorites',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: active
                                      ? Colors.white
                                      : RzColors.textPrimary)),
                        ],
                      ),
                    ),
                  );
                }
                final c = DemoSocial.marketCategories[i - 1];
                final active = c == filter;
                return GestureDetector(
                  onTap: () =>
                      ref.read(marketFilterProvider.notifier).state = c,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: active ? RzColors.brandGradient : null,
                      color: active ? null : RzColors.surface,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(color: RzColors.stroke),
                    ),
                    child: Text(c,
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: active
                                ? Colors.white
                                : RzColors.textPrimary)),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: visibleItems.isEmpty
                ? const Center(
                    child: Text('No items match your search',
                        style: TextStyle(color: RzColors.textSecondary)))
                : GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.72,
              ),
              itemCount: visibleItems.length,
              itemBuilder: (_, i) => _ItemCard(item: visibleItems[i]),
            ),
          ),
        ],
      ),
    );
  }

  void _sellSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (_) => const _SellForm(),
    );
  }
}

class _ItemCard extends ConsumerWidget {
  final MarketItem item;
  const _ItemCard({required this.item});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favs = ref.watch(marketFavoritesProvider);
    final sold = ref.watch(marketSoldProvider).contains(item.id);
    final fav = favs.contains(item.id);
    return GestureDetector(
      onTap: () => _detailSheet(context),
      child: Container(
        decoration: BoxDecoration(
          color: RzColors.surface,
          borderRadius: BorderRadius.circular(RzTheme.rLg),
          border: Border.all(color: RzColors.stroke),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RzMediaImage(
                      src: item.image,
                      fit: BoxFit.cover,
                      width: double.infinity),
                  if (item.images.length > 1)
                    Positioned(
                      left: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black45,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.photo_library_rounded,
                                size: 10, color: Colors.white),
                            const SizedBox(width: 4),
                            Text('${item.images.length}',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                    ),
                  if (sold)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: RzColors.danger,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: const Text('SOLD',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6)),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('৳${RzFormatters.compact(item.price)}',
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: RzColors.textPrimary)),
                  const SizedBox(height: 2),
                  Text(item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11.5, color: RzColors.textSecondary)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: RzColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(item.condition,
                            style: const TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w700,
                                color: RzColors.textSecondary)),
                      ),
                      const Spacer(),
                      // REAL persisted favorite toggle (heart = rz_market_favs).
                      GestureDetector(
                        onTap: () => ref
                            .read(marketFavoritesProvider.notifier)
                            .toggle(item.id),
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                              fav
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              size: 13,
                              color: fav
                                  ? RzColors.brandPink
                                  : RzColors.textTertiary),
                        ),
                      ),
                      const SizedBox(width: 3),
                      Text('${item.likes}',
                          style: const TextStyle(
                              fontSize: 9.5,
                              color: RzColors.textTertiary)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _detailSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.92,
        builder: (_, scroll) => _ItemDetail(item: item, scroll: scroll),
      ),
    );
  }
}

class _ItemDetail extends ConsumerWidget {
  final MarketItem item;
  final ScrollController scroll;

  const _ItemDetail({required this.item, required this.scroll});

  bool get isMine =>
      item.sellerId == DemoData.I.currentUserId &&
      DemoData.I.userMarketItems.any((m) => m.id == item.id);

  /// v4.4.0 ORDER FLOW — transparent 2% marketplace commission:
  ///  • buyer sees the full breakdown BEFORE confirming (no hidden cut)
  ///  • the fee lands in the FLAREX coin ledger, seller nets 98%
  ///  • the seller gets a REAL routed notification through the mesh
  ///  • the listing flips to SOLD on every device via the sold set
  void _orderSheet(BuildContext context, WidgetRef ref) {
    final fee = (item.price * 2 / 100).floor();
    final sellerGets = item.price - fee;
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Confirm order',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: RzColors.textPrimary)),
              const SizedBox(height: 6),
              Text(item.title,
                  style: const TextStyle(
                      fontSize: 13, color: RzColors.textSecondary)),
              const SizedBox(height: 16),
              _feeRow('Item price', '৳${RzFormatters.compact(item.price)}'),
              _feeRow('FLAREX marketplace fee (2%)',
                  '৳${RzFormatters.compact(fee)}'),
              const Divider(height: 20, color: RzColors.stroke),
              _feeRow('Seller receives',
                  '৳${RzFormatters.compact(sellerGets)}',
                  bold: true),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: GradientButton(
                  label: 'Place order · ৳${RzFormatters.compact(item.price)}',
                  onPressed: () {
                    Navigator.pop(sheetCtx);
                    // 1) SOLD flips everywhere the sold set syncs.
                    ref.read(marketSoldProvider.notifier).toggle(item.id);
                    // 2) REAL ledger entries (persisted + restored).
                    final now = DateTime.now().toIso8601String();
                    DemoData.I.paymentHistory.insert(0, {
                      'plan': 'Marketplace order · ${item.title}',
                      'amount': item.price,
                      'method': 'FLAREX Wallet',
                      'at': now,
                    });
                    DemoData.I.coinLedger.insert(0, {
                      'kind': 'marketplace_fee',
                      'detail': '2% of "${item.title}"',
                      'amount': fee,
                      'sellerId': item.sellerId,
                      'sellerReceives': sellerGets,
                      'at': now,
                    });
                    DemoData.I.logActivity(
                        'Ordered "${item.title}"', '৳${item.price} · fee ৳$fee');
                    // 3) Routed notification to the seller over FLAREX Direct.
                    if (RzSync.I.attached) {
                      unawaited(RzMesh.I.sendTo(item.sellerId, {
                        't': 'notify',
                        'kind': 'marketOrder',
                        'targetId': item.id,
                        'fromName': DemoData.I.me.username,
                        'preview':
                            'New order: "${item.title}" · ৳${RzFormatters.compact(sellerGets)}',
                      }));
                    }
                    snackbar(context,
                        'Order placed 🎉 Seller notified · fee ৳$fee ledgered');
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _feeRow(String label, String value, {bool bold = false}) =>
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 13,
                  color: bold ? RzColors.textPrimary : RzColors.textSecondary,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
          Text(value,
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: bold ? RzColors.accent : RzColors.textPrimary)),
        ],
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sold = ref.watch(marketSoldProvider).contains(item.id);
    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            children: [
              // Multi-photo carousel with a page indicator (1..4 photos).
              _ItemPhotos(images: item.images),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text('৳${RzFormatters.compact(item.price)}',
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: RzColors.textPrimary)),
                  ),
                  if (sold)
                    Container(
                      margin: const EdgeInsets.only(top: 6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: RzColors.danger,
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: const Text('SOLD',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8)),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(item.title,
                  style: const TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
              const SizedBox(height: 4),
              Text(
                  '${item.condition} · ${item.category} · ${item.location}${item.negotiable ? ' · Negotiable' : ''}',
                  style: const TextStyle(
                      fontSize: 12, color: RzColors.textSecondary)),
              const SizedBox(height: 14),
              Text(item.description,
                  style: const TextStyle(
                      fontSize: 13, height: 1.5, color: RzColors.textPrimary)),
              const SizedBox(height: 18),
              // Seller card — tap opens the seller's profile.
              GestureDetector(
                onTap: () => context.push('/user/${item.sellerId}'),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: RzColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: RzColors.stroke),
                  ),
                  child: Row(
                    children: [
                      Builder(builder: (context) {
                        final seller = DemoData.I.userById(item.sellerId);
                        return AppAvatar(src: seller.avatar, size: 42);
                      }),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Builder(builder: (context) {
                                  final seller =
                                      DemoData.I.userById(item.sellerId);
                                  return Flexible(
                                    child: Text('@${seller.username}',
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontFamily: ReelzoTheme.fontFamily,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: RzColors.textPrimary)),
                                  );
                                }),
                                const SizedBox(width: 5),
                                Builder(builder: (context) {
                                  final seller =
                                      DemoData.I.userById(item.sellerId);
                                  return seller.verified
                                      ? const VerifiedBadge(size: 13)
                                      : const SizedBox.shrink();
                                }),
                              ],
                            ),
                            const Text('Tap Chat to ask about this item',
                                style: TextStyle(
                                    fontSize: 10.5,
                                    color: RzColors.textSecondary)),
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: () => context.push('/chats'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: RzColors.surfaceHigh,
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(color: RzColors.stroke),
                          ),
                          child: const Text('Chat',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: RzColors.textPrimary)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // Owner tools — Edit / Mark as sold / Delete for MY listings.
              if (isMine)
                Row(
                  children: [
                    Expanded(
                      child: _OwnerChip(
                        icon: Icons.edit_outlined,
                        label: 'Edit',
                        onTap: () => _editListing(context, ref),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _OwnerChip(
                        icon: sold
                            ? Icons.inventory_2_outlined
                            : Icons.sell_outlined,
                        label: sold ? 'Undo sold' : 'Mark as sold',
                        onTap: () {
                          ref.read(marketSoldProvider.notifier).toggle(item.id);
                          snackbar(
                              context,
                              sold
                                  ? 'Listing is available again'
                                  : 'Marked as sold 🎉');
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _OwnerChip(
                        icon: Icons.delete_outline_rounded,
                        label: 'Delete',
                        danger: true,
                        onTap: () => _confirmDelete(context, ref),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 14),
              // v4.4.0 BUYER ORDER — a real order flow with the platform's
              // 2% marketplace commission, ledgered honestly (no silent
              // cut): seller receives 98%, FLAREX ledger takes 2%.
              if (!isMine && !sold)
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: GradientButton(
                        label: 'Order now · ৳${RzFormatters.compact(item.price)}',
                        onPressed: () => _orderSheet(context, ref),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 14),
              // Safety tips
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: RzColors.brandViolet.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: RzColors.brandViolet.withValues(alpha: 0.25)),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.verified_user_outlined,
                        size: 17, color: RzColors.accent),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Purchase protection: pay & chat only inside FLAREX KING. Meet in public places and inspect before paying.',
                        style: TextStyle(
                            fontSize: 11.5,
                            height: 1.45,
                            color: RzColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () {
                    ref.read(marketFavoritesProvider.notifier).toggle(item.id);
                    final favs = ref.read(marketFavoritesProvider);
                    snackbar(
                        context,
                        favs.contains(item.id)
                            ? 'Added to favorites ❤️'
                            : 'Removed from favorites');
                  },
                  child: Consumer(builder: (context, cref, _) {
                    final favs = cref.watch(marketFavoritesProvider);
                    final fav = favs.contains(item.id);
                    return Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: RzColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: RzColors.stroke),
                      ),
                      child: Icon(
                          fav
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: fav ? RzColors.brandPink : RzColors.textSecondary,
                          size: 22),
                    );
                  }),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: isMine
                        ? () => _editListing(context, ref)
                        : () {
                            // REAL: opens (creates) the DM thread with the seller.
                            final seller = DemoData.I.userById(item.sellerId);
                            final convId = ref
                                .read(chatRepoProvider)
                                .ensureDirectConversation(seller.id);
                            ref.read(chatRepoProvider).sendMessage(
                                  convId,
                                  Message(
                                    id: 'm_${DateTime.now().microsecondsSinceEpoch}',
                                    senderId: DemoData.I.currentUserId,
                                    type: MessageType.text,
                                    text:
                                        'Hi! Is "${item.title}" still available? 👀',
                                    minutesAgo: 0,
                                    status: MessageStatus.sent,
                                  ),
                                  DisappearAfter.off,
                                );
                            context.pop();
                            context.push('/chat/$convId');
                          },
                    child: Container(
                      height: 50,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: RzColors.brandGradient,
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Text(isMine ? 'Edit listing' : 'Message seller',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// REAL edit — renames / re-prices / re-describes my own listing.
  void _editListing(BuildContext context, WidgetRef ref) {
    final title = TextEditingController(text: item.title);
    final price = TextEditingController(text: '${item.price}');
    final desc = TextEditingController(text: item.description);
    final location = TextEditingController(text: item.location);
    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => AlertDialog(
        backgroundColor: RzColors.surfaceHigh,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RzTheme.rLg)),
        title: const Text('Edit listing',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: RzColors.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: title,
              style: const TextStyle(
                  color: RzColors.textPrimary, fontSize: 13.5),
              decoration: const InputDecoration(hintText: 'Item title'),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: price,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(
                      color: RzColors.textPrimary, fontSize: 13.5),
                  decoration: const InputDecoration(hintText: 'Price in ৳'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: location,
                  style: const TextStyle(
                      color: RzColors.textPrimary, fontSize: 13.5),
                  decoration: const InputDecoration(hintText: 'Location'),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: desc,
              maxLines: 3,
              style: const TextStyle(
                  color: RzColors.textPrimary, fontSize: 13),
              decoration: const InputDecoration(hintText: 'Description'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel',
                style: TextStyle(color: RzColors.textSecondary)),
          ),
          TextButton(
            onPressed: () {
              final i = DemoData.I.userMarketItems
                  .indexWhere((m) => m.id == item.id);
              if (i >= 0) {
                DemoData.I.userMarketItems[i] = MarketItem(
                  id: item.id,
                  title: title.text.trim().isEmpty
                      ? item.title
                      : title.text.trim(),
                  price:
                      int.tryParse(price.text.trim()) ?? item.price,
                  condition: item.condition,
                  category: item.category,
                  sellerId: item.sellerId,
                  images: item.images,
                  location: location.text.trim().isEmpty
                      ? item.location
                      : location.text.trim(),
                  likes: item.likes,
                  negotiable: item.negotiable,
                  description: desc.text.trim(),
                );
                ref.read(marketVersionProvider.notifier).state++;
                // v4.4.0: the edit TRAVELS — the old edit rewrote the
                // local list and every other device kept the stale copy.
                unawaited(RzSync.I.pushMarketItem(
                        DemoData.I.userMarketItems[i].toJson())
                    .catchError((_) {}));
              }
              Navigator.pop(ctx);
              Navigator.pop(context); // close the detail sheet too
              snackbar(context, 'Listing updated ✏️');
            },
            child: const Text('Save',
                style: TextStyle(
                    color: RzColors.accent, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => AlertDialog(
        backgroundColor: RzColors.surfaceHigh,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RzTheme.rLg)),
        title: const Text('Delete this listing?',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: RzColors.textPrimary)),
        content: Text('"${item.title}" will be removed from Marketplace.',
            style: const TextStyle(
                fontSize: 13, color: RzColors.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel',
                style: TextStyle(color: RzColors.textSecondary)),
          ),
          TextButton(
            onPressed: () {
              DemoData.I.userMarketItems
                  .removeWhere((m) => m.id == item.id);
              // v4.4.0: the deletion broadcasts obj-del — the listing
              // used to resurrect on peers (and here) via gossip merges.
              unawaited(RzSync.I.deleteMarketItem(item.id)
                  .catchError((_) {}));
              ref.read(marketVersionProvider.notifier).state++;
              Navigator.pop(ctx);
              Navigator.pop(context); // close the detail sheet
              snackbar(context, 'Listing deleted 🗑️');
            },
            child: const Text('Delete',
                style: TextStyle(
                    color: RzColors.danger, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

class _ItemPhotos extends StatefulWidget {
  final List<String> images;
  const _ItemPhotos({required this.images});

  @override
  State<_ItemPhotos> createState() => _ItemPhotosState();
}

class _ItemPhotosState extends State<_ItemPhotos> {
  final _page = PageController();
  int _index = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(RzTheme.rLg),
      child: Stack(
        children: [
          AspectRatio(
            aspectRatio: 1.5,
            child: PageView.builder(
              controller: _page,
              itemCount: widget.images.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => RzMediaImage(
                  src: widget.images[i], fit: BoxFit.cover),
            ),
          ),
          if (widget.images.length > 1) ...[
            Positioned(
              right: 10,
              top: 10,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black45,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text('${_index + 1}/${widget.images.length}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700)),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < widget.images.length; i++)
                    Container(
                      width: i == _index ? 14 : 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: i == _index
                            ? Colors.white
                            : Colors.white38,
                        borderRadius: BorderRadius.circular(100),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OwnerChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool danger;
  final VoidCallback onTap;

  const _OwnerChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: RzColors.surface,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
              color: danger
                  ? RzColors.danger.withValues(alpha: 0.5)
                  : RzColors.stroke),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 14,
                color: danger ? RzColors.danger : RzColors.accent),
            const SizedBox(width: 6),
            Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color:
                          danger ? RzColors.danger : RzColors.textPrimary)),
            ),
          ],
        ),
      ),
    );
  }
}

class _SellForm extends ConsumerStatefulWidget {
  const _SellForm();

  @override
  ConsumerState<_SellForm> createState() => _SellFormState();
}

class _SellFormState extends ConsumerState<_SellForm> {
  final _title = TextEditingController();
  final _price = TextEditingController();
  final _desc = TextEditingController();
  final _location = TextEditingController();
  String _category = 'Electronics';
  String _condition = 'Used';
  bool _negotiable = true;
  final _photos = <MediaPick>[];

  Future<void> _pickPhotos() async {
    final picks = await RzMediaPicker.photos(max: 4 - _photos.length);
    if (picks.isNotEmpty) setState(() => _photos.addAll(picks));
  }

  Future<void> _capturePhoto() async {
    final pick = await RzMediaPicker.photo(source: ImageSource.camera);
    if (pick != null) setState(() => _photos.add(pick));
  }

  @override
  void dispose() {
    _title.dispose();
    _price.dispose();
    _desc.dispose();
    _location.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('List an item',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: RzColors.textPrimary)),
            const SizedBox(height: 14),
            // Product photos — REAL gallery/camera picks
            SizedBox(
              height: 84,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _photos.length + 2,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  if (i == _photos.length) {
                    return GestureDetector(
                      onTap: _pickPhotos,
                      child: Container(
                        width: 74,
                        height: 80,
                        decoration: BoxDecoration(
                          color: RzColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: RzColors.brandPink, width: 1.4),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.photo_library_outlined,
                                color: RzColors.brandPink, size: 20),
                            SizedBox(height: 4),
                            Text('Gallery',
                                style: TextStyle(
                                    color: RzColors.textSecondary,
                                    fontSize: 9)),
                          ],
                        ),
                      ),
                    );
                  }
                  if (i == _photos.length + 1) {
                    return GestureDetector(
                      onTap: _capturePhoto,
                      child: Container(
                        width: 74,
                        height: 80,
                        decoration: BoxDecoration(
                          color: RzColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: RzColors.accent, width: 1.4),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.photo_camera_outlined,
                                color: RzColors.accent, size: 20),
                            SizedBox(height: 4),
                            Text('Camera',
                                style: TextStyle(
                                    color: RzColors.textSecondary,
                                    fontSize: 9)),
                          ],
                        ),
                      ),
                    );
                  }
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: RzMediaImage(
                        src: _photos[i].path, width: 74, height: 80),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  color: RzColors.textPrimary, fontSize: 14),
              decoration: const InputDecoration(hintText: 'Item title'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _price,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        color: RzColors.textPrimary, fontSize: 14),
                    decoration:
                        const InputDecoration(hintText: 'Price in ৳'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _category,
                    dropdownColor: RzColors.surfaceHigh,
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        color: RzColors.textPrimary, fontSize: 13),
                    decoration:
                        const InputDecoration(hintText: 'Category'),
                    items: DemoSocial.marketCategories
                        .where((c) => c != 'All')
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) =>
                        setState(() => _category = v ?? _category),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _location,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  color: RzColors.textPrimary, fontSize: 14),
              decoration: const InputDecoration(
                  hintText: 'Location (e.g. Dhanmondi, Dhaka)'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final c in ['New', 'Like new', 'Used'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => setState(() => _condition = c),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: _condition == c
                              ? RzColors.brandViolet.withValues(alpha: 0.2)
                              : RzColors.surface,
                          borderRadius: BorderRadius.circular(100),
                          border: Border.all(
                              color: _condition == c
                                  ? RzColors.accent
                                  : RzColors.stroke),
                        ),
                        child: Text(c,
                            style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _condition == c
                                    ? RzColors.accent
                                    : RzColors.textSecondary)),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _desc,
              maxLines: 3,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  color: RzColors.textPrimary, fontSize: 13),
              decoration: const InputDecoration(
                  hintText: 'Describe the condition, reason for selling…'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _negotiable,
              onChanged: (v) => setState(() => _negotiable = v),
              title: const Text('Price negotiable',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 13.5,
                      color: RzColors.textPrimary)),
            ),
            const SizedBox(height: 8),
            // Persistence is synchronous — publish is INSTANT (no fake
            // upload spinner).
            GestureDetector(
              onTap: () {
                if (_title.text.trim().isEmpty) {
                  snackbar(context, 'Add a title first', error: true);
                  return;
                }
                if (_photos.isEmpty) {
                  snackbar(context,
                      'Add at least one product photo 📸', error: true);
                  return;
                }
                DemoData.I.userMarketItems.insert(
                  0,
                  MarketItem(
                    id: 'mk_${DateTime.now().millisecondsSinceEpoch}',
                    title: _title.text.trim(),
                    price: int.tryParse(_price.text.trim()) ?? 0,
                    condition: _condition,
                    category: _category,
                    sellerId: DemoData.I.currentUserId,
                    // ALL picked photos go into the listing (1..4).
                    images: _photos.map((p) => p.path).toList(),
                    location: _location.text.trim().isEmpty
                        ? 'Near you'
                        : _location.text.trim(),
                    negotiable: _negotiable,
                    description: _desc.text.trim(),
                  ),
                );
                // v4.4.0 REAL network publish — photos are vault-published
                // FIRST (the old code pushed device-local picker paths that
                // every other phone rendered as broken images), then the
                // listing goes to the mesh so every FLAREX user sees it.
                final listing = DemoData.I.userMarketItems.first;
                unawaited(() async {
                  final vaulted = <String>[];
                  for (final img in listing.images) {
                    if (img.startsWith('/') && !img.startsWith('vault://')) {
                      final ref = await RzSync.I.uploadImageFile(img);
                      vaulted.add(ref ?? img);
                    } else {
                      vaulted.add(img);
                    }
                  }
                  final i = DemoData.I.userMarketItems
                      .indexWhere((x) => x.id == listing.id);
                  if (i >= 0) {
                    DemoData.I.userMarketItems[i] = MarketItem(
                      id: listing.id,
                      title: listing.title,
                      price: listing.price,
                      condition: listing.condition,
                      category: listing.category,
                      sellerId: listing.sellerId,
                      images: vaulted,
                      location: listing.location,
                      negotiable: listing.negotiable,
                      description: listing.description,
                    );
                    ref.read(marketVersionProvider.notifier).state++;
                  }
                  await RzSync.I
                      .pushMarketItem(
                          DemoData.I.userMarketItems.first.toJson())
                      .catchError((_) {});
                }());
                ref.read(marketVersionProvider.notifier).state++;
                Navigator.pop(context);
                snackbar(context, 'Listing published to Marketplace 🛍️');
              },
              child: Container(
                height: 50,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: RzColors.brandGradient,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: const Text('Publish listing',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
