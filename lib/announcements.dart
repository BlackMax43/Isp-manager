import 'package:flutter/material.dart';

import 'common.dart';

const announcementKinds = {'outage': 'Outage', 'maintenance': 'Maintenance', 'info': 'Notice'};

IconData announcementIcon(String? k) => switch (k) {
  'outage' => Icons.wifi_off_rounded,
  'maintenance' => Icons.construction_rounded,
  _ => Icons.campaign_rounded,
};

Future<List<Map<String, dynamic>>> loadActiveAnnouncements() async =>
    (await db
            .from('announcements')
            .select()
            .eq('active', true)
            .or('ends_at.is.null,ends_at.gt.${DateTime.now().toUtc().toIso8601String()}')
            .order('created_at', ascending: false)
            .limit(5))
        .cast<Map<String, dynamic>>();

/// Coloured notice shown at the top of the customer home screen.
class AnnouncementBanner extends StatelessWidget {
  final Map<String, dynamic> a;
  const AnnouncementBanner(this.a, {super.key});

  @override
  Widget build(BuildContext context) {
    final color = statusColor('${a['kind']}');
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark(context) ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(announcementIcon(a['kind']), color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${a['title']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                if ('${a['body'] ?? ''}'.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text('${a['body']}', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                ],
                const SizedBox(height: 4),
                Text(
                  '${announcementKinds[a['kind']] ?? 'Notice'} · ${fmtDateTime(a['created_at'])}',
                  style: TextStyle(color: cs.outline, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================ admin

class AnnouncementsPage extends StatefulWidget {
  const AnnouncementsPage({super.key});

  @override
  State<AnnouncementsPage> createState() => _AnnouncementsPageState();
}

class _AnnouncementsPageState extends State<AnnouncementsPage> with LiveRefresh {
  @override
  Set<String> get liveTables => const {'announcements'};

  @override
  void onLiveChange() => _reload();

  late Future<List<Map<String, dynamic>>> _rows = _load();

  Future<List<Map<String, dynamic>>> _load() async =>
      (await db.from('announcements').select().order('created_at', ascending: false).limit(100)).cast<Map<String, dynamic>>();

  void _reload() => setState(() => _rows = _load());

  bool _live(Map a) => a['active'] == true && (a['ends_at'] == null || DateTime.parse('${a['ends_at']}').isAfter(DateTime.now()));

  Future<void> _edit([Map<String, dynamic>? a]) async {
    final title = TextEditingController(text: a?['title'] ?? '');
    final body = TextEditingController(text: a?['body'] ?? '');
    var kind = '${a?['kind'] ?? 'outage'}';
    int? hours = a == null ? 24 : null; // auto-hide after
    final form = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setS) => AlertDialog(
          title: Text(a == null ? 'New announcement' : 'Edit announcement'),
          content: SizedBox(
            width: 460,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<String>(
                      segments: [
                        for (final e in announcementKinds.entries)
                          ButtonSegment(value: e.key, label: Text(e.value), icon: Icon(announcementIcon(e.key), size: 18)),
                      ],
                      selected: {kind},
                      showSelectedIcon: false,
                      onSelectionChanged: (s) => setS(() => kind = s.first),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: title,
                      maxLength: 120,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(labelText: 'Title', hintText: 'e.g. No internet in Brgy. Talomo'),
                      validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a title' : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: body,
                      maxLength: 2000,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Details (optional)',
                        hintText: 'What happened and when it will be fixed',
                      ),
                    ),
                    if (a == null) ...[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<int?>(
                        initialValue: hours,
                        decoration: const InputDecoration(labelText: 'Hide automatically after'),
                        items: const [
                          DropdownMenuItem(value: 6, child: Text('6 hours')),
                          DropdownMenuItem(value: 24, child: Text('1 day')),
                          DropdownMenuItem(value: 72, child: Text('3 days')),
                          DropdownMenuItem(value: 168, child: Text('1 week')),
                          DropdownMenuItem(value: null, child: Text('Never (hide it yourself)')),
                        ],
                        onChanged: (v) => setS(() => hours = v),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(d, true);
              },
              child: Text(a == null ? 'Post' : 'Save'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final data = {'title': title.text.trim(), 'body': body.text.trim(), 'kind': kind};
    try {
      if (a == null) {
        await db.from('announcements').insert({
          ...data,
          'active': true,
          if (hours != null) 'ends_at': DateTime.now().add(Duration(hours: hours!)).toUtc().toIso8601String(),
        });
      } else {
        await db.from('announcements').update(data).eq('id', a['id']);
      }
      if (mounted) showMsg(context, a == null ? 'Posted. Customers will see it on their home screen.' : 'Saved');
      _reload();
    } catch (e) {
      if (mounted) showMsg(context, errorText(e), error: true);
    }
  }

  Future<void> _setActive(Map a, bool on) async {
    try {
      await db.from('announcements').update({'active': on, if (on) 'ends_at': null}).eq('id', a['id']);
      _reload();
    } catch (e) {
      if (mounted) showMsg(context, errorText(e), error: true);
    }
  }

  Future<void> _delete(Map a) async {
    if (!await confirm(context, 'Delete announcement?', '"${a['title']}" will be removed.')) return;
    try {
      await db.from('announcements').delete().eq('id', a['id']);
      _reload();
    } catch (e) {
      if (mounted) showMsg(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Announcements')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'newAnnouncement',
        onPressed: _edit,
        icon: const Icon(Icons.campaign_rounded),
        label: const Text('New announcement'),
      ),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: Loader<List<Map<String, dynamic>>>(
          future: _rows,
          onRetry: _reload,
          builder: (rows) => rows.isEmpty
              ? const EmptyView(
                  Icons.campaign_outlined,
                  'No announcements',
                  sub: 'Tell customers about outages or maintenance. They\'ll see it on their home screen.',
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final a = rows[i];
                    final live = _live(a);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AppCard(
                        onTap: () => _edit(a),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            IconTile(announcementIcon(a['kind']), statusColor('${a['kind']}')),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${a['title']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                                  if ('${a['body'] ?? ''}'.isNotEmpty)
                                    Text(
                                      '${a['body']}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                                    ),
                                  const SizedBox(height: 4),
                                  Text(
                                    live
                                        ? (a['ends_at'] == null ? 'Showing to customers' : 'Showing until ${fmtDateTime(a['ends_at'])}')
                                        : 'Hidden · posted ${fmtDate(a['created_at'])}',
                                    style: TextStyle(color: live ? Brand.green : cs.outline, fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              children: [
                                Switch(value: live, onChanged: (v) => _setActive(a, v)),
                                IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline_rounded), onPressed: () => _delete(a)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
