import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';

final fmt = NumberFormat('#,##0.00');
final day = DateFormat('dd MMM yyyy');
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DB.i.init();
  runApp(const App());
}

class DB {
  DB._();
  static final i = DB._();
  Database? _db;
  Database get db => _db!;
  Future<void> init() async {
    final d = await getApplicationDocumentsDirectory();
    _db = await openDatabase(
      p.join(d.path, 'pharmacy.db'),
      version: 1,
      onCreate: (x, v) async {
        await x.execute(
          'CREATE TABLE meds(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT,category TEXT,unit TEXT,batch TEXT,expiry TEXT,cost REAL,price REAL,stock REAL,minStock REAL,created TEXT)',
        );
        await x.execute(
          'CREATE TABLE logs(id INTEGER PRIMARY KEY AUTOINCREMENT,type TEXT,medId INTEGER,medName TEXT,qty REAL,amount REAL,note TEXT,created TEXT)',
        );
        await x.execute(
          'CREATE TABLE cash(id INTEGER PRIMARY KEY AUTOINCREMENT,type TEXT,amount REAL,note TEXT,created TEXT)',
        );
      },
    );
  }

  Future<List<Map<String, dynamic>>> meds([String q = '']) => db.query(
    'meds',
    where: q.isEmpty ? null : 'name LIKE ? OR category LIKE ?',
    whereArgs: q.isEmpty ? null : ['%$q%', '%$q%'],
    orderBy: 'name',
  );
  Future<List<Map<String, dynamic>>> logs() =>
      db.query('logs', orderBy: 'created DESC');
  Future<List<Map<String, dynamic>>> cash() =>
      db.query('cash', orderBy: 'created DESC');
  Future<void> move(Map m, double q, String type, double amount) async {
    await db.transaction((t) async {
      final old = (m['stock'] as num).toDouble();
      final n = type == 'in' ? old + q : old - q;
      await t.update(
        'meds',
        {'stock': n < 0 ? 0 : n},
        where: 'id=?',
        whereArgs: [m['id']],
      );
      await t.insert('logs', {
        'type': type,
        'medId': m['id'],
        'medName': m['name'],
        'qty': q,
        'amount': amount,
        'note': '',
        'created': DateTime.now().toIso8601String(),
      });
      if (type == 'sale')
        await t.insert('cash', {
          'type': 'income',
          'amount': amount,
          'note': 'Sale: ${m['name']}',
          'created': DateTime.now().toIso8601String(),
        });
    });
  }

  Future<String> backup() async {
    final d = await getTemporaryDirectory();
    final f = File(
      p.join(
        d.path,
        'pharmacy_backup_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.csv',
      ),
    );
    final a = await meds(), b = await logs(), c = await cash();
    final s = StringBuffer('PHARMACY BACKUP\n\nMEDICINES\n');
    s.writeln('name,category,unit,batch,expiry,cost,price,stock,minStock');
    for (final x in a)
      s.writeln(
        [
          x['name'],
          x['category'],
          x['unit'],
          x['batch'],
          x['expiry'],
          x['cost'],
          x['price'],
          x['stock'],
          x['minStock'],
        ].map((z) => '"${z ?? ''}"').join(','),
      );
    s.write('\nLOGS\n');
    for (final x in b)
      s.writeln(
        [
          x['type'],
          x['medName'],
          x['qty'],
          x['amount'],
          x['created'],
        ].map((z) => '"${z ?? ''}"').join(','),
      );
    s.write('\nCASH\n');
    for (final x in c)
      s.writeln(
        [
          x['type'],
          x['amount'],
          x['note'],
          x['created'],
        ].map((z) => '"${z ?? ''}"').join(','),
      );
    await f.writeAsString(s.toString());
    return f.path;
  }
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext c) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'ဆေးဆိုင် စီမံခန့်ခွဲမှု',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff087f73)),
      scaffoldBackgroundColor: const Color(0xfff5f8f7),
    ),
    home: const Home(),
  );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;
  final titles = [
    'ခြုံငုံသုံးသပ်ချက်',
    'ဆေးစာရင်း',
    'အရောင်းမှတ်တမ်း',
    'ငွေစာရင်း',
  ];
  @override
  Widget build(BuildContext c) {
    final pages = [const Dash(), const Meds(), const Sales(), const Cash()];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          titles[tab],
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share),
            onPressed: () async {
              final f = await DB.i.backup();
              if (c.mounted) {
                await SharePlus.instance.share(
                  ShareParams(files: [XFile(f)], text: 'ဆေးဆိုင် backup'),
                );
              }
            },
          ),
        ],
      ),
      body: pages[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (x) => setState(() => tab = x),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.medication_outlined),
            selectedIcon: Icon(Icons.medication),
            label: 'ဆေးများ',
          ),
          NavigationDestination(
            icon: Icon(Icons.point_of_sale_outlined),
            selectedIcon: Icon(Icons.point_of_sale),
            label: 'အရောင်း',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet),
            label: 'ငွေစာရင်း',
          ),
        ],
      ),
    );
  }
}

class CardStat extends StatelessWidget {
  final String a, b;
  final IconData icon;
  final Color color;
  const CardStat(this.a, this.b, this.icon, this.color, {super.key});
  @override
  Widget build(BuildContext c) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icon, color: color),
          Text(a, style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
          Text(
            b,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    ),
  );
}

class Dash extends StatefulWidget {
  const Dash({super.key});
  @override
  State<Dash> createState() => _DashState();
}

class _DashState extends State<Dash> {
  List meds = [], logs = [], cash = [];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    meds = await DB.i.meds();
    logs = await DB.i.logs();
    cash = await DB.i.cash();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext c) {
    final low = meds
        .where((x) => (x['stock'] as num) <= (x['minStock'] as num))
        .length;
    final inc = cash
        .where((x) => x['type'] == 'income')
        .fold(0.0, (s, x) => s + (x['amount'] as num));
    final exp = cash
        .where((x) => x['type'] == 'expense')
        .fold(0.0, (s, x) => s + (x['amount'] as num));
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'ယနေ့ ${day.format(DateTime.now())}',
            style: TextStyle(color: Colors.grey.shade700),
          ),
          const SizedBox(height: 15),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.5,
            children: [
              CardStat(
                'ဆေးအမျိုးအစား',
                '${meds.length}',
                Icons.medication,
                Colors.teal,
              ),
              CardStat('Low stock', '$low', Icons.warning_amber, Colors.orange),
              CardStat(
                'ဝင်ငွေ',
                fmt.format(inc),
                Icons.trending_up,
                Colors.green,
              ),
              CardStat(
                'အသုံးစရိတ်',
                fmt.format(exp),
                Icons.trending_down,
                Colors.red,
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text(
            'လတ်တလော လုပ်ဆောင်ချက်',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          if (logs.isEmpty)
            const Padding(
              padding: EdgeInsets.all(25),
              child: Center(child: Text('မှတ်တမ်း မရှိသေးပါ')),
            )
          else
            ...logs
                .take(6)
                .map(
                  (x) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      child: Icon(
                        x['type'] == 'sale'
                            ? Icons.shopping_cart
                            : Icons.inventory_2,
                      ),
                    ),
                    title: Text('${x['medName']}'),
                    subtitle: Text(
                      x['type'] == 'sale'
                          ? 'အရောင်း • ${x['qty']} ခု'
                          : 'Stock ဝင် • ${x['qty']} ခု',
                    ),
                    trailing: Text(
                      fmt.format(x['amount']),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
        ],
      ),
    );
  }
}

class Meds extends StatefulWidget {
  const Meds({super.key});
  @override
  State<Meds> createState() => _MedsState();
}

class _MedsState extends State<Meds> {
  List data = [];
  String q = '';
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    data = await DB.i.meds(q);
    if (mounted) setState(() {});
  }

  Future<void> add() async {
    await showDialog(
      context: context,
      builder: (_) => AddMed(
        onSave: (m) async {
          await DB.i.db.insert('meds', m);
          load();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    backgroundColor: Colors.transparent,
    floatingActionButton: FloatingActionButton(
      onPressed: add,
      child: const Icon(Icons.add),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 5),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'ဆေးအမည် / အမျိုးအစား ရှာရန်',
              border: OutlineInputBorder(),
            ),
            onChanged: (v) {
              q = v;
              load();
            },
          ),
        ),
        Expanded(
          child: data.isEmpty
              ? const Center(
                  child: Text('ဆေးစာရင်း မရှိသေးပါ။ + ကိုနှိပ်ပြီး ထည့်ပါ'),
                )
              : ListView.builder(
                  itemCount: data.length,
                  itemBuilder: (_, i) {
                    final m = data[i];
                    final low = (m['stock'] as num) <= (m['minStock'] as num);
                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      child: ListTile(
                        onTap: () => showDialog(
                          context: context,
                          builder: (_) => Move(m, onDone: load),
                        ),
                        leading: CircleAvatar(
                          backgroundColor: low
                              ? Colors.orange.shade50
                              : Colors.teal.shade50,
                          child: Icon(
                            Icons.medication,
                            color: low ? Colors.orange : Colors.teal,
                          ),
                        ),
                        title: Text(
                          '${m['name']}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${m['category'] ?? 'အထွေထွေ'} • ${m['unit']}\nရောင်းဈေး ${fmt.format(m['price'])}',
                        ),
                        isThreeLine: true,
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '${m['stock']}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                                color: low ? Colors.orange : Colors.teal,
                              ),
                            ),
                            Text(
                              low ? 'Low stock' : 'လက်ကျန်',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    ),
  );
}

class AddMed extends StatefulWidget {
  final Future<void> Function(Map<String, dynamic>) onSave;
  const AddMed({required this.onSave, super.key});
  @override
  State<AddMed> createState() => _AddMedState();
}

class _AddMedState extends State<AddMed> {
  final n = TextEditingController(),
      cat = TextEditingController(),
      unit = TextEditingController(text: 'ဘူး'),
      cost = TextEditingController(),
      price = TextEditingController(),
      stock = TextEditingController(),
      min = TextEditingController(text: '5'),
      batch = TextEditingController(),
      expiry = TextEditingController();
  @override
  Widget build(BuildContext c) => AlertDialog(
    title: const Text('ဆေးအသစ်ထည့်ရန်'),
    content: SizedBox(
      width: 500,
      child: SingleChildScrollView(
        child: Column(
          children: [
            f(n, 'ဆေးအမည် *'),
            f(cat, 'အမျိုးအစား'),
            Row(
              children: [
                Expanded(child: f(unit, 'ယူနစ်')),
                const SizedBox(width: 8),
                Expanded(child: f(stock, 'လက်ကျန်', num: true)),
              ],
            ),
            Row(
              children: [
                Expanded(child: f(cost, 'ဝယ်ဈေး', num: true)),
                const SizedBox(width: 8),
                Expanded(child: f(price, 'ရောင်းဈေး', num: true)),
              ],
            ),
            Row(
              children: [
                Expanded(child: f(min, 'Minimum stock', num: true)),
                const SizedBox(width: 8),
                Expanded(child: f(batch, 'Batch')),
              ],
            ),
            f(expiry, 'သက်တမ်းကုန်ရက်'),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(c),
        child: const Text('မလုပ်တော့ပါ'),
      ),
      FilledButton(
        onPressed: () async {
          if (n.text.isEmpty) return;
          await widget.onSave({
            'name': n.text,
            'category': cat.text,
            'unit': unit.text.isEmpty ? 'ဘူး' : unit.text,
            'batch': batch.text,
            'expiry': expiry.text,
            'cost': double.tryParse(cost.text) ?? 0,
            'price': double.tryParse(price.text) ?? 0,
            'stock': double.tryParse(stock.text) ?? 0,
            'minStock': double.tryParse(min.text) ?? 0,
            'created': DateTime.now().toIso8601String(),
          });
          if (c.mounted) Navigator.pop(c);
        },
        child: const Text('သိမ်းမည်'),
      ),
    ],
  );
  Widget f(TextEditingController x, String l, {bool num = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: TextField(
      controller: x,
      keyboardType: num
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      decoration: InputDecoration(
        labelText: l,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    ),
  );
}

class Move extends StatefulWidget {
  final Map m;
  final VoidCallback onDone;
  const Move(this.m, {required this.onDone, super.key});
  @override
  State<Move> createState() => _MoveState();
}

class _MoveState extends State<Move> {
  final q = TextEditingController(), a = TextEditingController();
  String type = 'in';
  @override
  Widget build(BuildContext c) => AlertDialog(
    title: Text('${widget.m['name']} — Stock / အရောင်း'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DropdownButtonFormField(
          value: type,
          items: const [
            DropdownMenuItem(value: 'in', child: Text('Stock ဝင်')),
            DropdownMenuItem(
              value: 'sale',
              child: Text('အရောင်း (Stock ထွက်)'),
            ),
          ],
          onChanged: (v) => setState(() => type = v!),
          decoration: const InputDecoration(
            labelText: 'လုပ်ဆောင်ချက်',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: q,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'အရေအတွက်',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: a,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'စုစုပေါင်းငွေ',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(c),
        child: const Text('မလုပ်တော့ပါ'),
      ),
      FilledButton(
        onPressed: () async {
          final z = double.tryParse(q.text) ?? 0;
          if (z <= 0) return;
          await DB.i.move(widget.m, z, type, double.tryParse(a.text) ?? 0);
          widget.onDone();
          if (c.mounted) Navigator.pop(c);
        },
        child: const Text('သိမ်းမည်'),
      ),
    ],
  );
}

class Sales extends StatefulWidget {
  const Sales({super.key});
  @override
  State<Sales> createState() => _SalesState();
}

class _SalesState extends State<Sales> {
  List d = [];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    d = await DB.i.logs();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext c) {
    if (d.isEmpty)
      return const Center(child: Text('အရောင်းမှတ်တမ်း မရှိသေးပါ'));
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          ...d.map(
            (x) => Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.receipt_long)),
                title: Text('${x['medName']}'),
                subtitle: Text(
                  '${x['qty']} ခု • ${DateFormat('dd/MM HH:mm').format(DateTime.parse(x['created']))}',
                ),
                trailing: Text(
                  fmt.format(x['amount']),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class Cash extends StatefulWidget {
  const Cash({super.key});
  @override
  State<Cash> createState() => _CashState();
}

class _CashState extends State<Cash> {
  List d = [];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    d = await DB.i.cash();
    if (mounted) setState(() {});
  }

  Future<void> add() async {
    final a = TextEditingController(), n = TextEditingController();
    String type = 'expense';
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ငွေစာရင်းထည့်ရန်'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField(
              value: type,
              items: const [
                DropdownMenuItem(value: 'expense', child: Text('အသုံးစရိတ်')),
                DropdownMenuItem(value: 'income', child: Text('အခြားဝင်ငွေ')),
              ],
              onChanged: (v) => type = v!,
              decoration: const InputDecoration(labelText: 'အမျိုးအစား'),
            ),
            TextField(
              controller: a,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'ငွေပမာဏ'),
            ),
            TextField(
              controller: n,
              decoration: const InputDecoration(labelText: 'မှတ်ချက်'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('မလုပ်တော့ပါ'),
          ),
          FilledButton(
            onPressed: () async {
              await DB.i.db.insert('cash', {
                'type': type,
                'amount': double.tryParse(a.text) ?? 0,
                'note': n.text,
                'created': DateTime.now().toIso8601String(),
              });
              if (context.mounted) Navigator.pop(context);
              load();
            },
            child: const Text('သိမ်းမည်'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final inc = d
        .where((x) => x['type'] == 'income')
        .fold(0.0, (s, x) => s + (x['amount'] as num));
    final exp = d
        .where((x) => x['type'] == 'expense')
        .fold(0.0, (s, x) => s + (x['amount'] as num));
    final items = d.map(
      (x) => ListTile(
        leading: Icon(
          x['type'] == 'income' ? Icons.add_circle : Icons.remove_circle,
          color: x['type'] == 'income' ? Colors.green : Colors.red,
        ),
        title: Text(x['note'] ?? ''),
        trailing: Text(
          '${x['type'] == 'income' ? '+' : '-'} ${fmt.format(x['amount'])}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton(
        onPressed: add,
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Card(
            margin: const EdgeInsets.all(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  sum('ဝင်ငွေ', inc, Colors.green),
                  sum('အသုံးစရိတ်', exp, Colors.red),
                  sum('လက်ကျန်', inc - exp, Colors.teal),
                ],
              ),
            ),
          ),
          Expanded(
            child: d.isEmpty
                ? const Center(child: Text('ငွေစာရင်း မရှိသေးပါ'))
                : ListView(children: [...items]),
          ),
        ],
      ),
    );
  }

  Widget sum(String s, double x, Color c) => Column(
    children: [
      Text(s, style: TextStyle(color: c)),
      Text(fmt.format(x), style: const TextStyle(fontWeight: FontWeight.bold)),
    ],
  );
}
