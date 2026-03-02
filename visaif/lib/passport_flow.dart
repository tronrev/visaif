// lib/providers/passport_provider.dart
final passportProvider = StateProvider<PassportData>((ref) => null);

// lib/main.dart
void main() {
  runApp(
    ProviderScope(
      child: MaterialApp(
        home: PassportPromptScreen(),
      ),
    ),
  );
}

class PassportPromptScreen extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final passport = ref.watch(passportProvider);
    if (passport.value != null) {
      return PassportApp();
    }
    return PromptScreen();
  }
}

class PromptScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Scan Passport')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Do you want to scan your passport?'),
            SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => _scanPassport(context),
              child: Text('Scan Passport'),
            ),
            SizedBox(height: 10),
            ElevatedButton(
              onPressed: () => _skipScan(context),
              child: Text('Skip'),
            ),
          ],
        ),
      ),
    );
  }

  void _scanPassport(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => ScanPassportScreen()),
    );
  }

  void _skipScan(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => PassportApp()),
    );
  }
}

class ScanPassportScreen extends StatefulWidget {
  @override
  _ScanPassportScreenState createState() => _ScanPassportScreenState();
}

class _ScanPassportScreenState extends State<ScanPassportScreen> {
  late CameraController _controller;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    final cameras = await availableCameras();
    _controller = CameraController(
      cameras.first,
      ResolutionPreset.high,
    );
    await _controller.initialize();
    setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null || !_controller.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }
    return Scaffold(
      appBar: AppBar(title: Text('Scan Passport')),
      body: CameraPreview(_controller),
      floatingActionButton: FloatingActionButton(
        onPressed: _capturePassport,
        child: Icon(Icons.camera),
      ),
    );
  }

  void _capturePassport() async {
    final path = await _controller.takePicture();
    // Process image to extract passport data
    // Update state with scanned data
  }
}

// Remove hardcoded sample data from:
// - lib/main.dart
// - lib/models/passport_data.dart
// - Any data files in visaif/lib