import 'package:file_picker/file_picker.dart' as mobile_file_picker;
import 'package:file_selector/file_selector.dart' as desktop_file_selector;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:Visaif/src/features/browser/browser_download_service.dart';
import 'package:Visaif/src/features/profiles/profile.dart';
import 'package:Visaif/src/features/profiles/profile_providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(profilesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        centerTitle: true,
      ),
      body: ListView(
        children: [
          _buildSectionHeader(context, 'Profile Management'),
          if (profiles.isEmpty)
            const ListTile(
              title: Text('No profiles found'),
              subtitle:
                  Text('Profiles created via MRZ scanning will appear here.'),
            )
          else
            ...profiles.map((profile) => ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.person),
                  ),
                  title: Text(profile.displayName),
                  subtitle:
                      Text('${profile.nationality} • ${profile.passportNo}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            _ProfileDetailScreen(profile: profile),
                      ),
                    );
                  },
                )),
          const Divider(),
          _buildSectionHeader(context, 'Downloads'),
          const _DownloadLocationTile(),
          const Divider(),
          _buildSectionHeader(context, 'Join Community'),
          ListTile(
            leading: const Icon(Icons.send, color: Color(0xFF26A5E4)),
            title: const Text('Telegram Group'),
            subtitle: const Text('@visa_if'),
            trailing: const Icon(Icons.open_in_new, size: 20),
            onTap: () => _launchUrl('https://t.me/visa_if'),
          ),
          ListTile(
            leading: const Icon(Icons.wechat, color: Color(0xFF07C160)),
            title: const Text('WeChat Group'),
            subtitle: const Text('Scan QR code to join'),
            trailing: const Icon(Icons.qr_code, size: 20),
            onTap: () => _showWeChatQR(context),
          ),
          const Divider(),
          _buildSectionHeader(context, 'About Visaif'),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Version'),
            trailing: Text('0.1.2+25'),
          ),
          ListTile(
            leading: const Icon(Icons.language),
            title: const Text('Official Website'),
            subtitle: const Text('https://visaif.com'),
            trailing: const Icon(Icons.open_in_new, size: 20),
            onTap: () => _launchUrl('https://visaif.com'),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip),
            title: const Text('Privacy Policy'),
            subtitle: const Text('How we protect your data'),
            trailing: const Icon(Icons.open_in_new, size: 20),
            onTap: () => _launchUrl('https://visaif.com/privacy'),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
      ),
    );
  }

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _showWeChatQR(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('WeChat Group'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Scan the QR code to join our WeChat community:'),
            const SizedBox(height: 20),
            Image.asset(
              'assets/wechat_qr.jpg',
              fit: BoxFit.contain,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _DownloadLocationTile extends StatefulWidget {
  const _DownloadLocationTile();

  @override
  State<_DownloadLocationTile> createState() => _DownloadLocationTileState();
}

class _DownloadLocationTileState extends State<_DownloadLocationTile> {
  String? _directory;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadDirectory();
  }

  Future<void> _loadDirectory() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _directory = preferences.getString(
        BrowserDownloadService.downloadDirectoryPreferenceKey,
      );
      _loading = false;
    });
  }

  Future<void> _chooseDirectory() async {
    try {
      final isMobile =
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS);
      final selected = isMobile
          ? await mobile_file_picker.FilePicker.platform.getDirectoryPath(
              initialDirectory: _directory,
            )
          : await desktop_file_selector.getDirectoryPath(
              initialDirectory: _directory,
              confirmButtonText: 'Use this folder',
            );
      if (selected == null) return;
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(
        BrowserDownloadService.downloadDirectoryPreferenceKey,
        selected,
      );
      if (!mounted) return;
      setState(() => _directory = selected);
      _showMessage('Download folder updated');
    } on Exception catch (error, stackTrace) {
      debugPrint('Could not choose download folder: $error\n$stackTrace');
      if (mounted) _showMessage('Could not choose download folder');
    }
  }

  Future<void> _resetDirectory() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(
      BrowserDownloadService.downloadDirectoryPreferenceKey,
    );
    if (!mounted) return;
    setState(() => _directory = null);
    _showMessage('Using the default download location');
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = _loading
        ? 'Loading…'
        : _directory ??
            'Automatic: ~/Downloads on macOS; choose a location on mobile or when no desktop folder is available';
    return ListTile(
      leading: const Icon(Icons.download_outlined),
      title: const Text('Download location'),
      subtitle: Text(subtitle),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_directory != null)
            IconButton(
              tooltip: 'Use default download location',
              onPressed: _loading ? null : _resetDirectory,
              icon: const Icon(Icons.restart_alt),
            ),
          IconButton(
            tooltip: 'Choose download folder',
            onPressed: _loading ? null : _chooseDirectory,
            icon: const Icon(Icons.folder_open),
          ),
        ],
      ),
      onTap: _loading ? null : _chooseDirectory,
    );
  }
}

class _ProfileDetailScreen extends ConsumerWidget {
  final PassportProfile profile;

  const _ProfileDetailScreen({required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile Details'),
      ),
      body: ListView(
        children: [
          _buildDetailItem('Display Name', profile.displayName),
          const Divider(),
          _buildDetailItem('Given Name', profile.givenName),
          _buildDetailItem('Surname', profile.surname),
          if (profile.middleName != null && profile.middleName!.isNotEmpty)
            _buildDetailItem('Middle Name', profile.middleName!),
          _buildDetailItem('Passport No', profile.passportNo),
          _buildDetailItem('Nationality', profile.nationality),
          _buildDetailItem('Issuing Country', profile.issuingCountry),
          _buildDetailItem('Sex', profile.sex),
          _buildDetailItem('Date of Birth', profile.dateOfBirthIso),
          if (profile.placeOfBirth != null && profile.placeOfBirth!.isNotEmpty)
            _buildDetailItem('Place of Birth', profile.placeOfBirth!),
          if (profile.issueDateIso != null && profile.issueDateIso!.isNotEmpty)
            _buildDetailItem('Issue Date', profile.issueDateIso!),
          _buildDetailItem('Expiry Date', profile.expiryDateIso),
          if (profile.phone != null && profile.phone!.isNotEmpty)
            _buildDetailItem('Phone', profile.phone!),
          if (profile.email != null && profile.email!.isNotEmpty)
            _buildDetailItem('Email', profile.email!),
          const SizedBox(height: 32),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: ElevatedButton.icon(
              onPressed: () => _confirmDelete(context, ref),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete Profile'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade50,
                foregroundColor: Colors.red,
                minimumSize: const Size.fromHeight(50),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildDetailItem(String label, String value) {
    return ListTile(
      title:
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      subtitle: Text(value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
      dense: true,
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Profile?'),
        content: Text(
            'Are you sure you want to delete the profile for "${profile.displayName}"? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      ref.read(profilesProvider.notifier).remove(profile.id);
      if (context.mounted) {
        Navigator.pop(context); // Close detail screen
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Profile "${profile.displayName}" deleted')),
        );
      }
    }
  }
}
