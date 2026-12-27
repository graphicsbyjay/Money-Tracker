import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:another_telephony/telephony.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';

// Background SMS handler (must be top-level)
@pragma('vm:entry-point')
void backgroundMessageHandler(SmsMessage message) async {
  final parsed = SmsParser.parse(message.body ?? '', message.date);
  if (parsed != null) {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('sf_txs') ?? '[]';
    final List list = jsonDecode(raw);
    if (!list.any((e) => e['id'] == parsed.id)) {
      list.insert(0, parsed.toJson());
      await prefs.setString('sf_txs', jsonEncode(list));
    }
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SpendFlowApp());
}

class SpendFlowApp extends StatefulWidget {
  const SpendFlowApp({super.key});
  @override
  State<SpendFlowApp> createState() => _SpendFlowAppState();
}

class _SpendFlowAppState extends State<SpendFlowApp> {
  bool isDark = true;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SpendFlow Glass',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: isDark ? Brightness.dark : Brightness.light,
        fontFamily: 'Roboto',
        useMaterial3: true,
      ),
      home: HomeScreen(
        isDark: isDark,
        onToggleTheme: () => setState(() => isDark = !isDark),
      ),
    );
  }
}

// ---------------- DATA MODEL ----------------
class TxEntry {
  String id;
  String type; // 'expense' | 'income'
  String bucket; // 'needs' | 'wants' | 'savings' | 'income'
  String category;
  double amount;
  DateTime date;
  String note;
  bool isAuto;

  TxEntry({
    required this.id,
    required this.type,
    required this.bucket,
    required this.category,
    required this.amount,
    required this.date,
    required this.note,
    this.isAuto = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'bucket': bucket,
    'category': category,
    'amount': amount,
    'date': date.toIso8601String(),
    'note': note,
    'isAuto': isAuto,
  };

  factory TxEntry.fromJson(Map<String, dynamic> j) => TxEntry(
    id: j['id'],
    type: j['type'],
    bucket: j['bucket'],
    category: j['category'],
    amount: (j['amount'] as num).toDouble(),
    date: DateTime.parse(j['date']),
    note: j['note'] ?? '',
    isAuto: j['isAuto'] ?? false,
  );
}

// ---------------- SMS PARSER (INDIAN BANKS & UPI) ----------------
class SmsParser {
  static final _amountRegex = RegExp(
    r'(?:rs\.?|inr|₹)\s*([0-9,]+(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );

  static TxEntry? parse(String body, int? timestamp) {
    final lower = body.toLowerCase();
    final isDebit =
        lower.contains('debited') ||
        lower.contains('spent') ||
        lower.contains('paid') ||
        lower.contains('withdrawn') ||
        lower.contains('sent');
    final isCredit =
        lower.contains('credited') ||
        lower.contains('received') ||
        lower.contains('deposited');

    if (!isDebit && !isCredit) return null;

    final match = _amountRegex.firstMatch(body);
    if (match == null) return null;

    final amt = double.tryParse(match.group(1)!.replaceAll(',', ''));
    if (amt == null || amt <= 0) return null;

    final date = timestamp != null
        ? DateTime.fromMillisecondsSinceEpoch(timestamp)
        : DateTime.now();

    final type = isCredit && !isDebit ? 'income' : 'expense';
    String bucket = type == 'income' ? 'income' : 'needs';
    String category = type == 'income' ? 'Salary / Credit' : 'General Expense';

    if (type == 'expense') {
      if (RegExp(
        r'sip|mutual|zerodha|groww|coin|ppf|rd|fd|gold',
      ).hasMatch(lower)) {
        bucket = 'savings';
        category = 'Investments / Savings';
      } else if (RegExp(
        r'swiggy|zomato|netflix|spotify|bookmyshow|amazon|flipkart|myntra|cafe|pizza|kfc|starbucks',
      ).hasMatch(lower)) {
        bucket = 'wants';
        category = 'Dining / Shopping';
      } else if (RegExp(
        r'petrol|fuel|hpcl|iocl|bpcl|zepto|blinkit|bigbasket|rent|electricity|broadband|jio|airtel|emi|pharmacy',
      ).hasMatch(lower)) {
        bucket = 'needs';
        category = 'Bills / Essentials';
      }
    }

    return TxEntry(
      id: 'sms_${date.millisecondsSinceEpoch}_${amt.toInt()}',
      type: type,
      bucket: bucket,
      category: category,
      amount: amt,
      date: date,
      note: body.length > 55 ? '${body.substring(0, 55)}...' : body,
      isAuto: true,
    );
  }
}

// ---------------- GLASS CARD WIDGET ----------------
class GlassCard extends StatelessWidget {
  final Widget child;
  final bool isDark;
  final EdgeInsets padding;
  final Color? borderColor;

  const GlassCard({
    super.key,
    required this.child,
    required this.isDark,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? [
                      Colors.white.withOpacity(0.09),
                      Colors.white.withOpacity(0.03),
                    ]
                  : [
                      Colors.white.withOpacity(0.75),
                      Colors.white.withOpacity(0.45),
                    ],
            ),
            border: Border.all(
              color:
                  borderColor ??
                  (isDark
                      ? Colors.white.withOpacity(0.15)
                      : Colors.white.withOpacity(0.85)),
              width: 1.2,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

// ---------------- MAIN SCREEN ----------------
class HomeScreen extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;

  const HomeScreen({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final Telephony telephony = Telephony.instance;
  final currency = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );
  List<TxEntry> txs = [];
  String filter = 'all';

  // Theme Colors
  Color get bgColor =>
      widget.isDark ? const Color(0xFF07090F) : const Color(0xFFF4F8FF);
  Color get needsColor =>
      widget.isDark ? const Color(0xFF00F5D4) : const Color(0xFF0284C7);
  Color get wantsColor =>
      widget.isDark ? const Color(0xFFFF2A85) : const Color(0xFFFB923C);
  Color get savingsColor =>
      widget.isDark ? const Color(0xFF9B5DE5) : const Color(0xFF10B981);
  Color get incomeColor =>
      widget.isDark ? const Color(0xFFFEE440) : const Color(0xFF38BDF8);
  Color get textColor => widget.isDark ? Colors.white : const Color(0xFF0F172A);
  Color get mutedColor =>
      widget.isDark ? Colors.white60 : const Color(0xFF64748B);

  @override
  void initState() {
    super.initState();
    _loadData();
    _initSmsListener();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('sf_txs') ?? '[]';
    final List list = jsonDecode(raw);
    setState(() {
      txs = list.map((e) => TxEntry.fromJson(e)).toList()
        ..sort((a, b) => b.date.compareTo(a.date));
    });
  }

  Future<void> _saveData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'sf_txs',
      jsonEncode(txs.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _initSmsListener() async {
    final granted = await telephony.requestPhoneAndSmsPermissions ?? false;
    if (!granted) return;

    telephony.listenIncomingSms(
      onNewMessage: (SmsMessage msg) {
        final entry = SmsParser.parse(msg.body ?? '', msg.date);
        if (entry != null && !txs.any((e) => e.id == entry.id)) {
          setState(() => txs.insert(0, entry));
          _saveData();
        }
      },
      onBackgroundMessage: backgroundMessageHandler,
    );
  }

  Future<void> _syncPastSms() async {
    final granted = await telephony.requestPhoneAndSmsPermissions ?? false;
    if (!granted) return;

    final messages = await telephony.getInboxSms(
      columns: [SmsColumn.BODY, SmsColumn.DATE],
      sortOrder: [OrderBy(SmsColumn.DATE, sort: Sort.DESC)],
    );

    int added = 0;
    for (final msg in messages.take(150)) {
      final entry = SmsParser.parse(msg.body ?? '', msg.date);
      if (entry != null && !txs.any((e) => e.id == entry.id)) {
        txs.add(entry);
        added++;
      }
    }
    txs.sort((a, b) => b.date.compareTo(a.date));
    await _saveData();
    setState(() {});

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Synced $added new transactions from SMS')),
      );
    }
  }

  void _openEntryModal({TxEntry? existing}) {
    final isEdit = existing != null;
    String type = existing?.type ?? 'expense';
    String bucket = existing?.bucket ?? 'needs';
    final amtCtrl = TextEditingController(
      text: existing != null ? existing.amount.toStringAsFixed(0) : '',
    );
    final catCtrl = TextEditingController(text: existing?.category ?? '');
    final noteCtrl = TextEditingController(text: existing?.note ?? '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: GlassCard(
            isDark: widget.isDark,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isEdit ? 'Edit Entry' : 'Add Entry',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                        ),
                      ),
                      if (isEdit)
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.redAccent,
                          ),
                          onPressed: () {
                            setState(
                              () => txs.removeWhere((t) => t.id == existing.id),
                            );
                            _saveData();
                            Navigator.pop(ctx);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: ['expense', 'income'].map((t) {
                      final active = type == t;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            label: Center(child: Text(t.toUpperCase())),
                            selected: active,
                            onSelected: (_) => setModalState(() {
                              type = t;
                              bucket = t == 'income' ? 'income' : 'needs';
                            }),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  if (type == 'expense') ...[
                    const SizedBox(height: 10),
                    Row(
                      children: ['needs', 'wants', 'savings'].map((b) {
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: ChoiceChip(
                              label: Center(
                                child: Text(
                                  b[0].toUpperCase() + b.substring(1),
                                ),
                              ),
                              selected: bucket == b,
                              onSelected: (_) =>
                                  setModalState(() => bucket = b),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: amtCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Amount (₹)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: catCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Category (e.g. Groceries, Rent, SIP)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Note',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: needsColor,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () {
                        final amt = double.tryParse(amtCtrl.text);
                        if (amt == null || amt <= 0) return;

                        if (isEdit) {
                          existing.type = type;
                          existing.bucket = bucket;
                          existing.amount = amt;
                          existing.category = catCtrl.text.isEmpty
                              ? 'General'
                              : catCtrl.text;
                          existing.note = noteCtrl.text;
                        } else {
                          txs.insert(
                            0,
                            TxEntry(
                              id: 'man_${DateTime.now().millisecondsSinceEpoch}',
                              type: type,
                              bucket: bucket,
                              category: catCtrl.text.isEmpty
                                  ? 'General'
                                  : catCtrl.text,
                              amount: amt,
                              date: DateTime.now(),
                              note: noteCtrl.text,
                            ),
                          );
                        }
                        setState(() {});
                        _saveData();
                        Navigator.pop(ctx);
                      },
                      child: Text(
                        isEdit ? 'Save Changes' : 'Add Entry',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalIncome = txs
        .where((t) => t.type == 'income')
        .fold(0.0, (s, t) => s + t.amount);
    final totalNeeds = txs
        .where((t) => t.bucket == 'needs')
        .fold(0.0, (s, t) => s + t.amount);
    final totalWants = txs
        .where((t) => t.bucket == 'wants')
        .fold(0.0, (s, t) => s + t.amount);
    final totalSavings = txs
        .where((t) => t.bucket == 'savings')
        .fold(0.0, (s, t) => s + t.amount);
    final balance = totalIncome - (totalNeeds + totalWants + totalSavings);

    final filtered = filter == 'all'
        ? txs
        : txs.where((t) => t.bucket == filter || t.type == filter).toList();

    return Scaffold(
      backgroundColor: bgColor,
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEntryModal(),
        backgroundColor: needsColor,
        foregroundColor: Colors.black,
        child: const Icon(Icons.add, size: 28),
      ),
      body: Stack(
        children: [
          // Ambient Glowing Orbs for Glassmorphism
          Positioned(
            top: -70,
            left: -50,
            child: _glowOrb(
              widget.isDark ? const Color(0xFF00F5D4) : const Color(0xFF7DD3FC),
              240,
            ),
          ),
          Positioned(
            top: 220,
            right: -80,
            child: _glowOrb(
              widget.isDark ? const Color(0xFFFF2A85) : const Color(0xFFFDBA74),
              260,
            ),
          ),
          Positioned(
            bottom: -60,
            left: 40,
            child: _glowOrb(
              widget.isDark ? const Color(0xFF9B5DE5) : const Color(0xFFBAE6FD),
              220,
            ),
          ),

          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
              children: [
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'SpendFlow',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Sync SMS Inbox',
                          icon: Icon(Icons.sms_outlined, color: needsColor),
                          onPressed: _syncPastSms,
                        ),
                        IconButton(
                          tooltip: 'Switch Theme',
                          icon: Icon(
                            widget.isDark ? Icons.light_mode : Icons.dark_mode,
                            color: wantsColor,
                          ),
                          onPressed: widget.onToggleTheme,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Balance Card
                GlassCard(
                  isDark: widget.isDark,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'NET BALANCE',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 1.2,
                          color: mutedColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        currency.format(balance),
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _statCol('Income', totalIncome, incomeColor),
                          _statCol('Needs', totalNeeds, needsColor),
                          _statCol('Wants', totalWants, wantsColor),
                          _statCol('Savings', totalSavings, savingsColor),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Filter Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ['all', 'needs', 'wants', 'savings', 'income']
                        .map((f) {
                          final active = filter == f;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(f[0].toUpperCase() + f.substring(1)),
                              selected: active,
                              onSelected: (_) => setState(() => filter = f),
                            ),
                          );
                        })
                        .toList(),
                  ),
                ),
                const SizedBox(height: 12),

                // Transactions List
                if (filtered.isEmpty)
                  GlassCard(
                    isDark: widget.isDark,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'No entries yet. Tap the SMS icon above to auto-sync or + to add.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: mutedColor),
                        ),
                      ),
                    ),
                  )
                else
                  ...filtered.map((t) {
                    final dotColor = t.type == 'income'
                        ? incomeColor
                        : t.bucket == 'needs'
                        ? needsColor
                        : t.bucket == 'wants'
                        ? wantsColor
                        : savingsColor;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: GestureDetector(
                        onTap: () => _openEntryModal(existing: t),
                        child: GlassCard(
                          isDark: widget.isDark,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: dotColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          t.category,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: textColor,
                                          ),
                                        ),
                                        if (t.isAuto) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: dotColor.withOpacity(0.18),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              'AUTO',
                                              style: TextStyle(
                                                fontSize: 9,
                                                fontWeight: FontWeight.bold,
                                                color: dotColor,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${DateFormat('dd MMM, hh:mm a').format(t.date)} · ${t.note}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: mutedColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${t.type == 'income' ? '+' : '-'}${currency.format(t.amount)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                  color: t.type == 'income'
                                      ? incomeColor
                                      : textColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _glowOrb(Color color, double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withOpacity(widget.isDark ? 0.25 : 0.45),
      ),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
        child: const SizedBox(),
      ),
    );
  }

  Widget _statCol(String label, double val, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: mutedColor)),
        const SizedBox(height: 2),
        Text(
          currency.format(val),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}
