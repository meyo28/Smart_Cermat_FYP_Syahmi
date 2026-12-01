import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/database_helper.dart';
import '../services/profile_photo_storage.dart';
import '../widgets/profile_avatar.dart';
import '../theme/app_theme.dart';

const _brand = AppColors.accent;

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _nameCtrl = TextEditingController();
  final _incomeCtrl = TextEditingController();
  bool _loading = true;
  bool _busy = false; // picking or saving a photo
  String? _photoPath;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _incomeCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await DatabaseHelper().getProfile();
    if (!mounted) return;
    setState(() {
      _nameCtrl.text = (p?['name'] as String?) ?? '';
      final inc = p?['monthlyIncome'];
      _incomeCtrl.text = inc != null ? (inc as num).toStringAsFixed(2) : '';
      _photoPath = p?['photoPath'] as String?;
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

  // ---- photo ----------------------------------------------------------------

  /// Asks where the photo comes from. Returns 'camera', 'gallery' or 'remove'.
  Future<String?> _askPhotoAction() {
    final hasPhoto = _photoPath != null && File(_photoPath!).existsSync();
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined, color: _brand),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, color: _brand),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: AppColors.danger),
                title: const Text('Remove photo',
                    style: TextStyle(color: AppColors.danger)),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// The photo is saved straight away (it does not wait for "Save Profile").
  Future<void> _changePhoto() async {
    if (_busy) return;
    final action = await _askPhotoAction();
    if (action == null || !mounted) return;

    setState(() => _busy = true);
    try {
      if (action == 'remove') {
        await DatabaseHelper().setProfilePhoto(null);
        if (mounted) setState(() => _photoPath = null);
        return;
      }

      final picked = await ImagePicker().pickImage(
        source: action == 'camera' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
      if (picked == null) return; // cancelled

      final saved = await ProfilePhotoStorage.save(File(picked.path));
      if (saved == null) {
        _say('Could not save the photo. Please try again.');
        return;
      }
      await DatabaseHelper().setProfilePhoto(saved); // also deletes the old file
      if (mounted) setState(() => _photoPath = saved);
    } catch (e) {
      debugPrint('Profile photo error: $e');
      _say(action == 'camera'
          ? 'Could not open the camera. Check the camera permission.'
          : 'Could not open the gallery.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _avatar() {
    return Center(
      child: Semantics(
        button: true,
        label: 'Change profile photo',
        child: GestureDetector(
          onTap: _changePhoto,
          child: Stack(
            children: [
              ProfileAvatar(photoPath: _photoPath, radius: 52),
              if (_busy)
                const Positioned.fill(
                  child: CircleAvatar(
                    backgroundColor: AppColors.textFaint,
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                          strokeWidth: 3, color: Colors.white),
                    ),
                  ),
                ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: _brand,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.bg, width: 2),
                  ),
                  child: const Icon(Icons.photo_camera,
                      size: 16, color: AppColors.onAccent),
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
                  _avatar(),
                  const SizedBox(height: 8),
                  Text('Tap to change photo',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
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
                          backgroundColor: _brand),
                      onPressed: _save,
                      child: const Text('Save Profile',
                          style: TextStyle(color: AppColors.onAccent)),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
