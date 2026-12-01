import 'package:flutter/material.dart';
import '../models/database_helper.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _nameCtrl = TextEditingController();
  final _incomeCtrl = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await DatabaseHelper().getProfile();
    if (!mounted) return;
    setState(() {
      _nameCtrl.text = (p?['name'] as String?) ?? '';
      final inc = p?['monthlyIncome'];
      _incomeCtrl.text = inc != null ? (inc as num).toStringAsFixed(2) : '';
      _loading = false;
    });
  }

  Future<void> _save() async {
    await DatabaseHelper().saveProfile({
      'name': _nameCtrl.text.trim(),
      'monthlyIncome': double.tryParse(_incomeCtrl.text) ?? 0,
      'currency': 'RM',
    });
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profile saved')));
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('Profile'),
          backgroundColor: Colors.transparent,
          elevation: 0),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const CircleAvatar(
                      radius: 40,
                      backgroundColor: Color(0xFFE0F2F1),
                      child: Icon(Icons.person,
                          size: 45, color: Color(0xFF00796B))),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Full name',
                        border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: _incomeCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                        labelText: 'Expected monthly income (RM)',
                        border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 25),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF00796B)),
                      onPressed: _save,
                      child: const Text('Save Profile',
                          style: TextStyle(color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}