import 'dart:convert';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

// Your OpenWeatherMap API key.
const String apiKey = '815ec0bd19f24738fb8d278294a743f1';
const String defaultCity = 'Karachi';

void main() {
  runApp(const WeatherApp());
}

class WeatherApp extends StatelessWidget {
  const WeatherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Weather App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.transparent,
        textTheme: _poppinsTextTheme(),
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.orange,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

// ---------------- Models ----------------

class CurrentWeather {
  final String cityName;
  final String country;
  final double temp;
  final double feelsLike;
  final String description;
  final String mainCondition;
  final String icon;
  final int humidity;
  final double windSpeed; // metres per second
  final int pressure; // hPa

  const CurrentWeather({
    required this.cityName,
    required this.country,
    required this.temp,
    required this.feelsLike,
    required this.description,
    required this.mainCondition,
    required this.icon,
    required this.humidity,
    required this.windSpeed,
    required this.pressure,
  });

  factory CurrentWeather.fromJson(Map<String, dynamic> json) {
    final weather = (json['weather'] as List).first as Map<String, dynamic>;
    final main = json['main'] as Map<String, dynamic>;
    final wind = json['wind'] as Map<String, dynamic>;
    final sys = json['sys'] as Map<String, dynamic>;
    return CurrentWeather(
      cityName: json['name'] as String,
      country: sys['country'] as String? ?? '',
      temp: (main['temp'] as num).toDouble(),
      feelsLike: (main['feels_like'] as num).toDouble(),
      description: weather['description'] as String,
      mainCondition: weather['main'] as String,
      icon: weather['icon'] as String,
      humidity: main['humidity'] as int,
      windSpeed: (wind['speed'] as num).toDouble(),
      pressure: main['pressure'] as int,
    );
  }
}

class ForecastDay {
  final DateTime date;
  final String description;
  final String icon;
  final double minTemp;
  final double maxTemp;

  const ForecastDay({
    required this.date,
    required this.description,
    required this.icon,
    required this.minTemp,
    required this.maxTemp,
  });

  /// Groups the 3-hourly forecast entries by day, takes the first 5 days,
  /// and for each day computes the min/max temperature and the midday icon.
  static List<ForecastDay> listFromJson(Map<String, dynamic> json) {
    final int timezone =
        (json['city'] as Map<String, dynamic>?)?['timezone'] as int? ?? 0;
    final List<dynamic> list = json['list'] as List<dynamic>;

    final Map<String, List<Map<String, dynamic>>> byDay = {};
    for (final item in list) {
      final entry = item as Map<String, dynamic>;
      final int dt = entry['dt'] as int;
      final DateTime local = DateTime.fromMillisecondsSinceEpoch(
        (dt + timezone) * 1000,
        isUtc: true,
      );
      final String key = DateFormat('yyyy-MM-dd').format(local);
      byDay.putIfAbsent(key, () => []).add(entry);
    }

    final List<ForecastDay> days = [];
    for (final key in byDay.keys.take(5)) {
      final entries = byDay[key]!;
      double minTemp = double.infinity;
      double maxTemp = double.negativeInfinity;
      Map<String, dynamic>? middayEntry;
      int closestToNoon = 1 << 30;

      for (final entry in entries) {
        final main = entry['main'] as Map<String, dynamic>;
        final double low = (main['temp_min'] as num).toDouble();
        final double high = (main['temp_max'] as num).toDouble();
        if (low < minTemp) minTemp = low;
        if (high > maxTemp) maxTemp = high;

        final int dt = entry['dt'] as int;
        final DateTime local = DateTime.fromMillisecondsSinceEpoch(
          (dt + timezone) * 1000,
          isUtc: true,
        );
        final int diff = (local.hour - 12).abs();
        if (diff < closestToNoon) {
          closestToNoon = diff;
          middayEntry = entry;
        }
      }

      final chosen = middayEntry ?? entries.first;
      final weather =
          (chosen['weather'] as List).first as Map<String, dynamic>;
      final int dt = chosen['dt'] as int;
      final DateTime local = DateTime.fromMillisecondsSinceEpoch(
        (dt + timezone) * 1000,
        isUtc: true,
      );

      days.add(
        ForecastDay(
          date: DateTime(local.year, local.month, local.day),
          description: weather['description'] as String,
          icon: weather['icon'] as String,
          minTemp: minTemp,
          maxTemp: maxTemp,
        ),
      );
    }
    return days;
  }
}

// ---------------- API service ----------------

class WeatherService {
  static const String _baseUrl =
      'https://api.openweathermap.org/data/2.5';

  static Future<CurrentWeather> fetchCurrent(String city) async {
    final uri = Uri.parse(
      '$_baseUrl/weather?q=${Uri.encodeComponent(city)}&appid=$apiKey&units=metric',
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode == 200) {
      return CurrentWeather.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    } else if (response.statusCode == 404) {
      throw Exception('City not found');
    } else {
      throw Exception('Failed to load weather (${response.statusCode})');
    }
  }

  static Future<List<ForecastDay>> fetchForecast(String city) async {
    final uri = Uri.parse(
      '$_baseUrl/forecast?q=${Uri.encodeComponent(city)}&appid=$apiKey&units=metric',
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode == 200) {
      return ForecastDay.listFromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    } else if (response.statusCode == 404) {
      throw Exception('City not found');
    } else {
      throw Exception('Failed to load forecast (${response.statusCode})');
    }
  }
}

// ---------------- Helpers ----------------

/// Gradient background for each weather condition.
List<Color> gradientFor(String mainCondition) {
  switch (mainCondition) {
    case 'Clear':
      // Sunny: warm orange.
      return const [Color(0xFFFF7E5F), Color(0xFFFEB47B)];
    case 'Rain':
    case 'Drizzle':
    case 'Thunderstorm':
      // Rainy: dark blue.
      return const [Color(0xFF0F2027), Color(0xFF2C5364)];
    case 'Snow':
      return const [Color(0xFF83A4D4), Color(0xFFB6FBFF)];
    case 'Clouds':
      // Cloudy: grey.
      return const [Color(0xFF4B5563), Color(0xFF9CA3AF)];
    default:
      // Mist, Haze, Fog and anything else: soft grey-green.
      return const [Color(0xFF3E5151), Color(0xFFDECBA4)];
  }
}

String iconUrl(String iconCode, {String size = '@2x'}) =>
    'https://openweathermap.org/img/wn/$iconCode$size.png';

String capitalize(String text) {
  if (text.isEmpty) return text;
  return text[0].toUpperCase() + text.substring(1);
}

/// Poppins as the app font.
///
/// google_fonts builds its text theme on the framework's TextTheme class,
/// while this app uses the material_ui package, which has its own
/// TextTheme class — so the Poppins styles are copied across field by
/// field. (TextStyle itself is the same dart:ui class on both sides.)
TextTheme _poppinsTextTheme() {
  final base = GoogleFonts.poppinsTextTheme().apply(
        bodyColor: Colors.white,
        displayColor: Colors.white,
      );
  return TextTheme(
    displayLarge: base.displayLarge,
    displayMedium: base.displayMedium,
    displaySmall: base.displaySmall,
    headlineLarge: base.headlineLarge,
    headlineMedium: base.headlineMedium,
    headlineSmall: base.headlineSmall,
    titleLarge: base.titleLarge,
    titleMedium: base.titleMedium,
    titleSmall: base.titleSmall,
    bodyLarge: base.bodyLarge,
    bodyMedium: base.bodyMedium,
    bodySmall: base.bodySmall,
    labelLarge: base.labelLarge,
    labelMedium: base.labelMedium,
    labelSmall: base.labelSmall,
  );
}

/// Frosted-glass card used all over the app.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.25),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

// ---------------- Screen 1: Home ----------------

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  CurrentWeather? _weather;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _search(defaultCity);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search(String city) async {
    final query = city.trim();
    if (query.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final weather = await WeatherService.fetchCurrent(query);
      if (!mounted) return;
      setState(() {
        _weather = weather;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().contains('City not found')
          ? 'City not found. Please check the spelling and try again.'
          : 'Could not load weather. Check your internet and try again.';
      setState(() {
        _isLoading = false;
        _error = message;
      });
      if (_weather != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Color> gradient = _weather == null
        ? const [Color(0xFF1F2937), Color(0xFF374151)]
        : gradientFor(_weather!.mainCondition);

    return Scaffold(
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 600),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: gradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                _buildSearchBar(),
                const SizedBox(height: 20),
                Expanded(
                  child: _isLoading && _weather == null
                      ? const Center(
                          child:
                              CircularProgressIndicator(color: Colors.white),
                        )
                      : _weather == null
                          ? _buildErrorView()
                          : _buildWeatherView(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: TextField(
        controller: _searchController,
        textInputAction: TextInputAction.search,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          hintText: 'Search city...',
          hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
          prefixIcon: const Icon(Icons.search, color: Colors.white70),
          suffixIcon: IconButton(
            icon: const Icon(Icons.send, color: Colors.white),
            onPressed: () => _search(_searchController.text),
          ),
          border: InputBorder.none,
        ),
        onSubmitted: _search,
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.location_off, size: 64, color: Colors.white70),
          const SizedBox(height: 16),
          Text(
            _error ?? 'City not found',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Try another city name.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () => _search(
              _searchController.text.isEmpty
                  ? defaultCity
                  : _searchController.text,
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black87,
              padding:
                  const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  Widget _buildWeatherView() {
    final weather = _weather!;
    final List<Widget> infoCards = <Widget>[
      _infoCard(
        icon: Icons.water_drop,
        label: 'Humidity',
        value: '${weather.humidity}%',
      ),
      _infoCard(
        icon: Icons.air,
        label: 'Wind Speed',
        value: '${(weather.windSpeed * 3.6).toStringAsFixed(1)} km/h',
      ),
      _infoCard(
        icon: Icons.thermostat,
        label: 'Feels Like',
        value: '${weather.feelsLike.round()}°',
      ),
      _infoCard(
        icon: Icons.speed,
        label: 'Pressure',
        value: '${weather.pressure} hPa',
      ),
    ];

    return SingleChildScrollView(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 500),
        child: Column(
          key: ValueKey<String>(weather.cityName),
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              '${weather.cityName}, ${weather.country}',
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              DateFormat('EEEE, MMM d').format(DateTime.now()),
              style: TextStyle(
                fontSize: 14,
                color: Colors.white.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 8),
            Image.network(
              iconUrl(weather.icon, size: '@4x'),
              width: 150,
              height: 150,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.wb_sunny,
                size: 120,
                color: Colors.white,
              ),
            ),
            Text(
              '${weather.temp.round()}°',
              style: const TextStyle(
                fontSize: 84,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                height: 1,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              capitalize(weather.description),
              style: const TextStyle(fontSize: 18, color: Colors.white),
            ),
            Text(
              'Feels like ${weather.feelsLike.round()}°',
              style: TextStyle(
                fontSize: 14,
                color: Colors.white.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 28),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisExtent: 112,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
              ),
              itemCount: infoCards.length,
              itemBuilder: (context, index) => infoCards[index],
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ForecastScreen(city: weather.cityName),
                    ),
                  );
                },
                icon: const Icon(Icons.calendar_month),
                label: const Text(
                  'See 5-Day Forecast',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black87,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _infoCard({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.white, size: 26),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- Screen 2: 5-day forecast ----------------

class ForecastScreen extends StatefulWidget {
  final String city;

  const ForecastScreen({super.key, required this.city});

  @override
  State<ForecastScreen> createState() => _ForecastScreenState();
}

class _ForecastScreenState extends State<ForecastScreen> {
  List<ForecastDay>? _days;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadForecast();
  }

  Future<void> _loadForecast() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final days = await WeatherService.fetchForecast(widget.city);
      if (!mounted) return;
      setState(() {
        _days = days;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error =
            'Could not load forecast. Check your internet and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(
          widget.city,
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1F2937), Color(0xFF111827)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  )
                : _error != null
                    ? _buildErrorView()
                    : _buildForecastList(),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.cloud_off, size: 64, color: Colors.white70),
          const SizedBox(height: 16),
          Text(
            _error ?? 'Could not load forecast',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _loadForecast,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black87,
              padding:
                  const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  Widget _buildForecastList() {
    final days = _days!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: kToolbarHeight),
        const Text(
          '5-Day Forecast',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: ListView.builder(
            itemCount: days.length,
            itemBuilder: (context, index) {
              final day = days[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: GlassCard(
                  child: Row(
                    children: [
                      SizedBox(
                        width: 92,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              DateFormat('EEEE').format(day.date),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              DateFormat('MMM d').format(day.date),
                              style: const TextStyle(
                                fontSize: 13,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Image.network(
                        iconUrl(day.icon),
                        width: 56,
                        height: 56,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.cloud,
                          size: 40,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          capitalize(day.description),
                          style: const TextStyle(
                            fontSize: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${day.maxTemp.round()}°',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            '${day.minTemp.round()}°',
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
