import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/app_colors.dart';
import '../../utils/format.dart';
import '../../widgets/common.dart';
import 'component_detail_screen.dart';
import 'dashboard_screen.dart' show dueText, keepTogether;
import 'dashboard_theme.dart';
import '../auth/welcome_screen.dart';

// The receipt opens full screen (receipt_viewer.dart); it is still opened through this library.
export 'receipt_viewer.dart' show showReceipt;

/// Reminders sheet.
/// Lists the reminders stored for this motorcycle (reminders table, newest first). Opening one marks it read.
Future<void> showReminders(BuildContext context) async {
  final app = AppScope.read(context);
  final moto = app.selected!;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: DashColors.page,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => _RemindersSheet(
      app: app,
      moto: moto,
      onOpenComponent: (key) => Navigator.of(context).push(ComponentDetailScreen.route(key)),
    ),
  );
}

/// The content of the reminders sheet: the header with Mark all read and Close, the summary, the cards and the
/// footnote; everything updates live from [app].
class _RemindersSheet extends StatelessWidget {
  const _RemindersSheet({required this.app, required this.moto, required this.onOpenComponent});

  final AppState app;
  final Motorcycle moto;
  final void Function(String componentKey) onOpenComponent;

  static const emptyText = 'No reminders. All components are on track.';
  static const footnote =
      'Sent when a part reaches 80% of its interval. Turn notifications on or off in Profile & Settings.';
  static const markAllLabel = 'Mark all reminders as read';
  static const markAllText = 'Mark all read';

  /// "2 new · 1 overdue, 1 due soon", or "All read" when everything has been opened.
  String summary(List<Reminder> list) {
    final unread = list.where((r) => !r.isRead).toList();
    if (unread.isEmpty) return 'All read';
    final overdue = unread.where((r) => r.dueStatus == MaintenanceStatus.overdue).length;
    final dueSoon = unread.where((r) => r.dueStatus == MaintenanceStatus.dueSoon).length;
    final counts = [if (overdue > 0) '$overdue overdue', if (dueSoon > 0) '$dueSoon due soon'].join(', ');
    return '${unread.length} new · $counts';
  }

  @override
  Widget build(BuildContext context) {
    final t = DashType.of(context, reference: DashType.listReferenceWidth);
    return SafeArea(
      child: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final list = app.remindersFor(moto);
          final unread = list.where((r) => !r.isRead).length;
          final statuses = {for (final s in app.statusesFor(moto)) s.rule.ruleId: s};
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(t.gap(14), t.gap(20), t.gap(14), t.gap(24)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _RemindersHeader(
                t: t,
                onMarkAllRead: unread == 0 ? null : () => app.markAllRemindersRead(moto),
                onClose: () => Navigator.of(context).pop(),
              ),
              if (list.isEmpty) ...[
                SizedBox(height: t.gap(14)),
                const SuccessBanner(emptyText),
              ] else ...[
                SizedBox(height: t.gap(4)),
                Text(summary(list),
                    key: const ValueKey('reminders-summary'),
                    style: t.style(13, FontWeight.w400, DashColors.secondary)),
                SizedBox(height: t.gap(14)),
                for (final (i, r) in list.indexed) ...[
                  if (i > 0) SizedBox(height: t.gap(10)),
                  _ReminderCard(
                    key: ValueKey('reminder-card-${r.reminderId}'),
                    t: t,
                    reminder: r,
                    status: statuses[r.ruleId],
                    odometer: moto.currentOdometer,
                    name: app.ruleById(r.ruleId)?.componentName ?? 'Component',
                    onTap: () {
                      app.markReminderRead(r);
                      Navigator.of(context).pop();
                      final rule = app.ruleById(r.ruleId);
                      if (rule != null) onOpenComponent(rule.componentKey);
                    },
                  ),
                ],
                SizedBox(height: t.gap(6)),
                Text(footnote,
                    key: const ValueKey('reminders-footnote'),
                    style: t.style(12, FontWeight.w400, DashColors.secondary, height: 1.4)),
              ],
            ]),
          );
        },
      ),
    );
  }
}

/// The sheet's header: "Reminders", "Mark all read" (only while something is unread) and the close button. With
/// large text the link goes under the title instead of overflowing.
class _RemindersHeader extends StatelessWidget {
  const _RemindersHeader({required this.t, this.onMarkAllRead, required this.onClose});

  final DashType t;
  final VoidCallback? onMarkAllRead;
  final VoidCallback onClose;

  static const titleText = 'Reminders';

  @override
  Widget build(BuildContext context) {
    final titleStyle = t.style(20, FontWeight.w700, DashColors.ink);
    final title = Text(titleText, style: titleStyle);
    final close = SquareButton('x', tooltip: 'Close', onTap: onClose);
    final link = onMarkAllRead == null ? null : _MarkAllReadLink(t: t, onTap: onMarkAllRead!);
    return LayoutBuilder(builder: (context, c) {
      if (link == null) {
        return Row(children: [Expanded(child: title), SizedBox(width: t.gap(12)), close]);
      }
      final scaler = MediaQuery.textScalerOf(context);
      double width(String text, TextStyle style) =>
          (TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textScaler: scaler)
                ..layout())
              .width;
      final fits = width(titleText, titleStyle) +
              width(_RemindersSheet.markAllText, t.style(14, FontWeight.w600, DashColors.link)) +
              t.gap(12) * 2 <=
          c.maxWidth - 40;
      if (fits) {
        return Row(children: [
          Expanded(child: title),
          SizedBox(width: t.gap(12)),
          link,
          SizedBox(width: t.gap(12)),
          close,
        ]);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: title), SizedBox(width: t.gap(12)), close]),
        SizedBox(height: t.gap(4)),
        Align(alignment: Alignment.centerLeft, child: link),
      ]);
    });
  }
}

/// "Mark all read": a link with no background, taking the taps 48 dp high.
class _MarkAllReadLink extends StatelessWidget {
  const _MarkAllReadLink({required this.t, required this.onTap});

  final DashType t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: _RemindersSheet.markAllLabel,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          label: _RemindersSheet.markAllLabel,
          excludeSemantics: true,
          child: InkWell(
            key: const ValueKey('mark-all-read'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(t.gap(8)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(_RemindersSheet.markAllText, style: t.style(14, FontWeight.w600, DashColors.link)),
              ),
            ),
          ),
        ),
      );
}

/// One reminder: a status bar on the left, the component with the live distance (or the status label when it is
/// read), the stored message and when it was sent. The whole card opens the component.
class _ReminderCard extends StatelessWidget {
  const _ReminderCard({
    super.key,
    required this.t,
    required this.reminder,
    required this.status,
    required this.odometer,
    required this.name,
    required this.onTap,
  });

  final DashType t;
  final Reminder reminder;
  final ComponentStatus? status;
  final int odometer;
  final String name;
  final VoidCallback onTap;

  /// "Sent today" when it was created today, "Sent 4 Dec 2026" otherwise.
  String get _sent => dateOnly(reminder.createdAt) == today() ? 'Sent today' : 'Sent ${fmtDate(reminder.createdAt)}';

  @override
  Widget build(BuildContext context) {
    final r = reminder;
    final overdue = r.dueStatus == MaintenanceStatus.overdue;
    final live = status;
    final right = !r.isRead && live != null && live.status == r.dueStatus
        ? keepTogether(dueText(live, odometer))
        : StatusStyle.of(r.dueStatus).label;
    final rightColour = r.isRead ? DashColors.secondary : (overdue ? DashColors.overdue : DashColors.dueSoon);
    final barColour = r.isRead ? DashColors.cardBorder : (overdue ? DashColors.overdueBar : DashColors.dueSoonBar);
    final nameColour = r.isRead ? DashColors.secondary : DashColors.ink;
    final messageColour = r.isRead ? DashColors.secondary : DashColors.muted;
    final nameStyle = t.style(15, FontWeight.w600, nameColour);
    // the dot sits on the first line of the name, whatever the text size
    final nameLine = MediaQuery.textScalerOf(context).scale(t.size(15)) * DashType.normal;
    final sent = _sent;
    final spoken = '$name, $right. ${r.message} $sent. ${r.isRead ? 'Read' : 'Unread'}.';
    return Semantics(
      button: true,
      label: spoken,
      excludeSemantics: true,
      child: Material(
        color: r.isRead ? DashColors.readCard : DashColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.gap(14)),
          side: const BorderSide(color: DashColors.cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: t.gap(4),
              child: ColoredBox(color: barColour),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: t.gap(48)),
              child: Padding(
                padding: EdgeInsets.fromLTRB(t.gap(4 + 14), t.gap(12), t.gap(14), t.gap(12)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (!r.isRead) ...[
                      SizedBox(
                        height: nameLine,
                        child: Center(
                          child: Container(
                            key: ValueKey('reminder-dot-${r.reminderId}'),
                            width: t.gap(8),
                            height: t.gap(8),
                            decoration: const BoxDecoration(color: DashColors.accent, shape: BoxShape.circle),
                          ),
                        ),
                      ),
                      SizedBox(width: t.gap(8)),
                    ],
                    Expanded(child: Text(name, style: nameStyle)),
                    SizedBox(width: t.gap(10)),
                    Text(right,
                        key: const ValueKey('reminder-right'),
                        maxLines: 1,
                        softWrap: false,
                        style: t.style(12, FontWeight.w600, rightColour)),
                  ]),
                  SizedBox(height: t.gap(4)),
                  Text(r.message, style: t.style(13, FontWeight.w400, messageColour, height: 1.4)),
                  SizedBox(height: t.gap(6)),
                  Text(sent, style: t.style(12, FontWeight.w400, DashColors.secondary)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Rate the mechanic who recorded [record] (reviews table). Returns true when a review was saved.
Future<bool> showRateMechanic(BuildContext context, ServiceRecord record) async {
  final saved = await showAppSheet<bool>(context,
      title: 'Rate mechanic',
      gap: 14,
      children: (sheet) => [
            _RateSheet(record: record, app: AppScope.read(context), onDone: () => Navigator.of(sheet).pop(true)),
          ]);
  return saved ?? false;
}

class _RateSheet extends StatefulWidget {
  const _RateSheet({required this.record, required this.app, required this.onDone});

  final ServiceRecord record;
  final AppState app;
  final VoidCallback onDone;

  @override
  State<_RateSheet> createState() => _RateSheetState();
}

class _RateSheetState extends State<_RateSheet> {
  final _comment = TextEditingController();
  int _rating = 5;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await widget.app.rateMechanic(record: widget.record, rating: _rating, comment: _comment.text);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.record;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
      Text('${r.recordedByName ?? 'Mechanic'}${r.atWorkshop ? ' · ${r.workshopName}' : ''} · ${fmtDate(r.serviceDate)}',
          style: ts(13, regular, AppColors.muted)),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            tooltip: '$i star${i == 1 ? '' : 's'}',
            onPressed: () => setState(() => _rating = i),
            icon: Icon(Icons.star_rounded, size: 36, color: i <= _rating ? AppColors.warn : AppColors.border),
          ),
      ]),
      AppInput(
        controller: _comment,
        hint: 'What went well? (optional)',
        minLines: 2,
        maxLines: 4,
        fontWeight: medium,
        textCapitalization: TextCapitalization.sentences,
      ),
      if (_error != null) ErrorBanner(_error!),
      AppButton('Send Review', busy: _busy, onPressed: _send),
    ]);
  }
}

/// Log out confirmation.
Future<void> showLogOut(BuildContext context) {
  return showAppSheet(context, title: 'Log out?', gap: 14, children: (sheet) {
    return [
      Text('You will need to log in again to see your motorcycles and reminders.',
          style: ts(13, regular, AppColors.muted, 1.45)),
      AppButton('Log Out', onPressed: () async {
        final app = AppScope.read(context);
        final nav = Navigator.of(context);
        Navigator.of(sheet).pop();
        await app.logout();
        nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false);
      }),
      AppButton('Stay logged in', kind: ButtonKind.secondary, onPressed: () => Navigator.of(sheet).pop()),
    ];
  });
}

/// Odometer confirmation sheet. Returns true when confirmed.
Future<bool> confirmOdometerSheet(BuildContext context, {required int km, required String message}) async {
  final ok = await showAppSheet<bool>(context, title: 'Confirm odometer', gap: 14, children: (sheet) {
    return [
      Row(spacing: 12, children: [
        const IconBox('gauge', size: 44, radius: 12, iconSize: 22),
        Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
          Text('Current odometer', style: ts(12, regular, AppColors.muted)),
          Text(fmtKm(km), style: ts(24, bold)),
        ]),
      ]),
      Text(message, style: ts(13, regular, AppColors.muted, 1.45)),
      AppButton('Confirm', onPressed: () => Navigator.of(sheet).pop(true)),
      AppButton('Cancel', kind: ButtonKind.secondary, onPressed: () => Navigator.of(sheet).pop(false)),
    ];
  });
  return ok ?? false;
}
