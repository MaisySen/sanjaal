import 'glass/glass_sheet.dart';
import 'session_bound_state.dart';
import 'ph.dart';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'ui.dart';

const _giftIcons = <String, PhData>{
  'rose': Ph.local_florist,
  'heart': Ph.favorite,
  'momo': Ph.ramen_dining,
  'crown': Ph.workspace_premium,
  'himal': Ph.landscape,
  'rocket': Ph.rocket_launch,
};

/// Read-only gifts until server operation lookup and replay safety are verified.
Future<void> showGiftSheet(BuildContext context, Session session, String postId, String username, {String? path, void Function(Map<String, dynamic> gift)? onSent}) {
  return showReviewedGlassSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => _GiftSheet(session: session, postId: postId, username: username, path: path ?? '/posts/$postId/gifts', onSent: onSent),
  );
}

class _GiftSheet extends StatefulWidget {
  const _GiftSheet({required this.session, required this.postId, required this.username, required this.path, this.onSent});
  final String path;
  final void Function(Map<String, dynamic> gift)? onSent;
  final Session session;
  final String postId;
  final String username;
  @override
  State<_GiftSheet> createState() => _GiftSheetState();
}

class _GiftSheetState extends State<_GiftSheet> with SessionBoundState<_GiftSheet> {
  @override Session get viewSession=>widget.session;
  @override void sessionRetired(){gifts=[];balance=null;}

  List<Map<String, dynamic>> gifts = [];
  int? balance;
  bool loading = true;
  String? readError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted || !sessionActive) return;
    setState(() { loading = true; readError = null; });
    try {
      final g = await widget.session.call('GET', '/gifts');
      if(!mounted || !sessionActive)return;
      final w = await widget.session.call('GET', '/wallet');
      if (!mounted || !sessionActive) return;
      setState(() {
        gifts = ((g['data'] as List).cast<Map<String, dynamic>>());
        balance = (w['balance'] as num).toInt();
        loading = false;
      });
    } catch (e) {
      if (!mounted || !sessionActive) return;
      setState(() { loading = false; readError = t_('Could not load this.'); });
    }
  }

  bool _affords(Map<String, dynamic> g) => balance == null || (g['coins'] as num) <= balance!;

  @override
  Widget build(BuildContext context) {
    if(!sessionActive)return Padding(padding:const EdgeInsets.all(20),child:Text(t_('This screen belongs to another signed-in session. Close it and sign in again to continue.')));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Avatar(user: {'username': widget.username, 'name': widget.username}, radius: 20),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tf_('Gifts for @{u}', {'u': widget.username}), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(t_('A gift costs coins from your wallet.'), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            ])),
          ]),
          if (balance != null) Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const PhIcon('coins', size: 16),
                  const SizedBox(width: 6),
                  Flexible(child: Text(tf_('Your balance: {n} coins', {'n': balance}), maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700))),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(14)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PhIcon('info', size: 18, color: scheme.onSurfaceVariant),
              const SizedBox(width: 10),
              Expanded(child: Text(t_('Gift sending is unavailable. No coins will be spent here. You can still view gifts and your balance.'), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.35))),
            ]),
          ),
          const SizedBox(height: 14),
          if (loading)
            const Padding(padding: EdgeInsets.symmetric(vertical: 36), child: Center(child: CircularProgressIndicator()))
          else if (readError != null)
            Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Column(children: [
              Text(readError!, textAlign: TextAlign.center),
              const SizedBox(height: 14),
              OutlinedButton(onPressed: _load, child: Text(t_('Try again'))),
            ]))
          else if (gifts.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Column(children: [
              PhIcon('gift', size: 28, color: scheme.onSurfaceVariant),
              const SizedBox(height: 10),
              Text(t_('No gifts to show right now.'), textAlign: TextAlign.center, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 14),
              OutlinedButton(onPressed: _load, child: Text(t_('Try again'))),
            ]))
          else
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: largeText ? 2 : 3,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: largeText ? 184 : 140,
              children: [
                for (final g in gifts)
                  _GiftCard(
                    gift: g,
                    affordable: _affords(g),
                  ),
              ],
            ),
        ]),
      ),
    );
  }
}

class _GiftCard extends StatelessWidget {
  const _GiftCard({required this.gift, required this.affordable});
  final Map<String, dynamic> gift;
  final bool affordable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = gift['name'].toString();
    return Opacity(
      opacity: affordable ? 1 : 0.55,
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        // Read-only until gift sending and its server replay safety are verified.
        child: InkWell(
          onTap: null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: scheme.primary.withValues(alpha: 0.12)),
                child: PhIcon(_giftIcons[gift['key']] ?? Ph.card_giftcard, size: 24, color: scheme.primary),
              ),
              const SizedBox(height: 8),
              Text(name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 3),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                PhIcon('coins', size: 12, color: scheme.onSurfaceVariant),
                const SizedBox(width: 4),
                Flexible(child: Text(tf_('{n} coins', {'n': gift['coins']}), maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant))),
              ]),
              if (!affordable) Padding(padding: const EdgeInsets.only(top: 2), child: Text(t_('Not enough coins'), maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelSmall?.copyWith(color: scheme.error))),
            ]),
          ),
        ),
      ),
    );
  }
}
