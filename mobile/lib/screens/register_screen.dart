import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../config/theme.dart';
import '../config/constants.dart';
import '../l10n/app_localizations.dart';
import '../services/api.dart';
import '../services/location_service.dart';
import '../widgets/auth_widgets.dart';
import 'login_screen.dart';
import '../main.dart';

/// Registration screen for ZEGA-ALERT.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  _RegisterScreenState createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen>
    with TickerProviderStateMixin {
  // Form controllers
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // Focus nodes
  final _nameFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();

  // State
  bool _isLoading = false;
  bool _verificationPending = false;
  bool _verificationCodeSent = false;
  bool _verificationComplete = false;
  bool _useEmailForOtp = false;
  String _error = '';
  String? _selectedRegion;
  String? _selectedSubCity;
  bool _acceptedTerms = false;
  bool _isKeyboardVisible = false;
  bool _useDeviceLocation = false;
  bool _isFetchingLocation = false;

  // Animations
  late AnimationController _fadeController;
  late AnimationController _slideController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _setupFocusListeners();
  }

  void _initAnimations() {
    _fadeController = AnimationController(
      duration: ZegaTheme.durationNormal,
      vsync: this,
    );
    _slideController = AnimationController(
      duration: ZegaTheme.durationNormal,
      vsync: this,
    );

    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOutCubic,
    );
    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero).animate(
          CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic),
        );

    _fadeController.forward();
    _slideController.forward();
  }

  void _setupFocusListeners() {
    _nameFocus.addListener(_onFocusChange);
    _phoneFocus.addListener(_onFocusChange);
    _emailFocus.addListener(_onFocusChange);
    _passwordFocus.addListener(_onFocusChange);
    _confirmPasswordFocus.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    final keyboardVisible =
        _nameFocus.hasFocus ||
        _phoneFocus.hasFocus ||
        _emailFocus.hasFocus ||
        _passwordFocus.hasFocus ||
        _confirmPasswordFocus.hasFocus;
    if (keyboardVisible != _isKeyboardVisible && mounted) {
      setState(() => _isKeyboardVisible = keyboardVisible);
    }
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _slideController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _confirmPasswordFocus.dispose();
    super.dispose();
  }

  /// Normalize phone number to local format expected by backend
  String _normalizePhone(String raw) {
    var p = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (p.startsWith('+251')) {
      p = p.substring(4);
    } else if (p.startsWith('251') && p.length > 9) {
      p = p.substring(3);
    }
    if (p.isEmpty || p.startsWith('0')) return p;
    return p.length == 9 ? '0$p' : p;
  }

  /// Validate full name
  String? _validateName(String? value) {
    final loc = AppLocalizations.of(context);
    if (value == null || value.trim().isEmpty) {
      return loc.required;
    }
    if (value.trim().length < 2) {
      return 'Name must be at least 2 characters';
    }
    return null;
  }

  /// Validate phone number (Ethiopian mobile) - required for registration
  String? _validatePhone(String? value) {
    final loc = AppLocalizations.of(context);
    if (value == null || value.trim().isEmpty) {
      return loc.required;
    }
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (RegExp(r'^[79]\d{8}$').hasMatch(digits)) {
      return null;
    }
    return 'Enter 9 digits after +251, starting with 7 or 9.';
  }

  /// Validate email (optional)
  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Email is required for verification';
    }
    if (RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim()))
      return null;
    return 'Enter a valid email address';
  }

  /// Validate password
  String? _validatePassword(String? value) {
    final loc = AppLocalizations.of(context);
    if (value == null || value.isEmpty) {
      return loc.required;
    }
    if (value.length < 8) {
      return 'Password must be at least 8 characters';
    }
    return null;
  }

  /// Validate confirm password
  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password';
    }
    if (value != _passwordController.text) {
      return 'Passwords do not match';
    }
    return null;
  }

  String _friendlyError(Object e) {
    final s = e.toString();
    if (s.toLowerCase().contains('already exists') ||
        s.toLowerCase().contains('duplicate')) {
      return 'An account with this phone number or email already exists.';
    }
    if (s.toLowerCase().contains('validation') ||
        s.toLowerCase().contains('invalid')) {
      return 'Please check your information and try again.';
    }
    return Api.userMessage(
      e,
      fallback: 'Registration could not be completed. Please try again.',
    );
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_acceptedTerms) {
      setState(
        () => _error = 'You must accept the Terms of Service and Privacy Policy to register.',
      );
      return;
    }
    if (!mounted) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _error = '';
      _isLoading = true;
    });

    try {
      final phone = _normalizePhone(_phoneController.text.trim());
      final email = _emailController.text.trim().toLowerCase();

      if (!_verificationComplete) {
        dynamic otpResponse;
        if (!_verificationPending) {
          try {
            final registered = await Api.post('/auth/register', {
              'full_name': _nameController.text.trim(),
              'phone': '+251${_phoneController.text.trim()}',
              'email': email,
              'otp_method': _useEmailForOtp ? 'email' : 'phone',
              'password': _passwordController.text,
              'region': _selectedRegion,
              'sub_city': _selectedSubCity,
              'accepted_terms': true,
              'accepted_privacy': true,
            });
            if (registered == null) {
              setState(
                () => _error =
                    'Your account could not be confirmed. Please try again.',
              );
              return;
            }
            _verificationPending = true;
            _verificationCodeSent = true;
            otpResponse = registered;
          } on ApiException catch (e) {
            if (e.statusCode == 409 ||
                e.message.toLowerCase().contains('already exists')) {
              setState(
                () => _error = 'This phone number or email already has an account. Sign in or reset your password.',
              );
              return;
            }
            if (e.statusCode == 429 || e.statusCode == 503) {
              _verificationPending = true;
              _verificationCodeSent = e.statusCode == 429;
            }
            rethrow;
          }
        } else if (_useEmailForOtp) {
          otpResponse = await Api.post('/auth/request-email-otp', {
            'email': email,
            'purpose': 'verify_email',
          });
          _verificationCodeSent = true;
        } else {
          otpResponse = await Api.post('/auth/request-otp', {
            'contact': phone,
            'purpose': 'verify_phone',
          });
          _verificationCodeSent = true;
        }

        final devOtp = otpResponse is Map
            ? otpResponse['devOtp']?.toString()
            : null;
        final verified = _useEmailForOtp
            ? await _askEmailOtp(email)
            : await _askOtp(phone, fallbackCode: devOtp);
        if (!mounted) return;
        if (!verified) {
          setState(
            () => _error = 'Your account was created, but verification is not complete. Send another code to continue.',
          );
          return;
        }
        _verificationPending = false;
        _verificationComplete = true;
      }

      // Step 3: Auto-login after registration
      if (!mounted) return;
      final data = await Api.post('/auth/login', {
        'phone': phone,
        'password': _passwordController.text,
      });

      await Api.setToken(
        data['accessToken'],
        userId: data['user']['id'] as String,
      );
      await Api.setRefreshToken(data['refreshToken']);
      await Api.setProfile(data['user'] as Map<String, dynamic>?);
      _verificationComplete = false;

      if (!mounted) return;
      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const MainShell()));
    } catch (e) {
      if (mounted) {
        setState(() => _error = _friendlyError(e));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<bool> _askEmailOtp(String email) async {
    final controller = TextEditingController();
    String? verificationError;
    bool verifying = false;
    try {
      final result = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            Future<void> verify() async {
              final code = controller.text.trim();
              if (!RegExp(r'^\d{6}$').hasMatch(code)) {
                setDialogState(
                  () => verificationError = 'Enter the 6-digit code.',
                );
                return;
              }

              setDialogState(() {
                verifying = true;
                verificationError = null;
              });
              try {
                await Api.post('/auth/verify-email-otp', {
                  'email': email,
                  'code': code,
                  'purpose': 'verify_email',
                });
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop(true);
                }
              } catch (error) {
                if (!dialogContext.mounted) return;
                setDialogState(() {
                  verifying = false;
                  verificationError =
                      error is ApiException && error.statusCode == 400
                      ? 'That code is incorrect or expired. Please try again.'
                      : Api.userMessage(
                          error,
                          fallback: 'We could not verify this email. Please try again.',
                        );
                });
              }
            }

            return AlertDialog(
              title: const Text('Verify your email first'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Enter the 6-digit code sent to $email.'),
                  const SizedBox(height: 16),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      counterText: '',
                      hintText: '000000',
                    ),
                    autofocus: true,
                    enabled: !verifying,
                  ),
                  if (verificationError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      verificationError!,
                      style: TextStyle(
                        color: Theme.of(dialogContext).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: verifying
                      ? null
                      : () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Not now'),
                ),
                FilledButton(
                  onPressed: verifying ? null : verify,
                  child: verifying
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Verify email'),
                ),
              ],
            );
          },
        ),
      );
      return result == true;
    } finally {
      controller.dispose();
    }
  }

  Future<bool> _askOtp(String phone, {String? fallbackCode}) async {
    final loc = AppLocalizations.of(context);
    final controller = TextEditingController();
    String? verificationError;
    bool verifying = false;
    try {
      final result = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            Future<void> verify() async {
              final code = controller.text.trim();
              if (!RegExp(r'^\d{6}$').hasMatch(code)) {
                setDialogState(
                  () => verificationError = 'Enter the 6-digit code.',
                );
                return;
              }

              setDialogState(() {
                verifying = true;
                verificationError = null;
              });
              try {
                await Api.post('/auth/verify-otp', {
                  'contact': phone,
                  'code': code,
                  'purpose': 'verify_phone',
                });
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop(true);
                }
              } catch (error) {
                if (!dialogContext.mounted) return;
                setDialogState(() {
                  verifying = false;
                  verificationError =
                      error is ApiException && error.statusCode == 400
                      ? 'That code is incorrect or expired. Please try again.'
                      : Api.userMessage(
                          error,
                          fallback: 'We could not verify this code. Please try again.',
                        );
                });
              }
            }

            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ZegaTheme.radiusXLarge),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: ZegaTheme.primaryNavy.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(
                        ZegaTheme.radiusMedium,
                      ),
                    ),
                    child: const Icon(
                      Icons.sms_outlined,
                      color: ZegaTheme.primaryNavy,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(loc.verifyPhoneNumber)),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (fallbackCode != null && fallbackCode.isNotEmpty) ...[
                    Text(
                      loc.smsDemoCodeNotice,
                      style: ZegaTheme.bodyMedium.copyWith(height: 1.5),
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      fallbackCode,
                      style: ZegaTheme.headlineSmall.copyWith(
                        letterSpacing: 8,
                        color: ZegaTheme.primaryNavy,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ] else
                    Text(
                      loc.enterOtpSentTo(phone),
                      style: ZegaTheme.bodyMedium.copyWith(height: 1.5),
                    ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    style: ZegaTheme.headlineSmall.copyWith(letterSpacing: 8),
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: '000000',
                      filled: true,
                      fillColor: ZegaTheme.surfaceVariant,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(
                          ZegaTheme.radiusLarge,
                        ),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(
                          ZegaTheme.radiusLarge,
                        ),
                        borderSide: const BorderSide(
                          color: ZegaTheme.primaryNavy,
                          width: 2,
                        ),
                      ),
                    ),
                    autofocus: true,
                    enabled: !verifying,
                  ),
                  if (verificationError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      verificationError!,
                      style: ZegaTheme.bodySmall.copyWith(
                        color: ZegaTheme.secondaryText,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: verifying
                      ? null
                      : () => Navigator.of(dialogContext).pop(false),
                  child: Text(loc.notNow, style: ZegaTheme.labelLarge),
                ),
                FilledButton(
                  onPressed: verifying ? null : verify,
                  child: verifying
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(loc.verify),
                ),
              ],
            );
          },
        ),
      );
      return result == true;
    } finally {
      controller.dispose();
    }
  }

  void _navigateToLogin() {
    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  Future<void> _onToggleUseLocation(bool? value) async {
    final enabled = value ?? false;
    setState(() {
      _useDeviceLocation = enabled;
      _error = '';
      if (!enabled) {
        _selectedRegion = null;
        _selectedSubCity = null;
      }
    });

    if (!enabled) {
      return;
    }

    setState(() => _isFetchingLocation = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _error = 'Location access is unavailable. You can continue without sharing your location.';
            _useDeviceLocation = false;
            _isFetchingLocation = false;
          });
        }
        return;
      }

      final pos = await LocationService.best(
        gpsTimeout: const Duration(seconds: 8),
      );
      if (pos == null) {
        if (mounted) {
          setState(() {
            _error = 'Could not determine your location. You can continue without sharing it.';
            _useDeviceLocation = false;
            _isFetchingLocation = false;
          });
        }
        return;
      }

      final geo = await LocationService.reverseGeocode(
        pos.latitude,
        pos.longitude,
      );
      String? matchedRegion;
      String? matchedSubCity;

      if (geo != null) {
        final rName = (geo['region'] ?? geo['city'] ?? '')
            .toString()
            .toLowerCase();
        if (rName.isNotEmpty) {
          for (final r in ethiopianRegions) {
            if (rName.contains(r.toLowerCase()) ||
                r.toLowerCase().contains(rName)) {
              matchedRegion = r;
              break;
            }
          }
        }
        if (matchedRegion != null) {
          final subCities = subCitiesByRegion[matchedRegion] ?? [];
          final cName = (geo['city'] ?? geo['locality'] ?? '')
              .toString()
              .toLowerCase();
          if (cName.isNotEmpty) {
            for (final sc in subCities) {
              if (cName.contains(sc.toLowerCase()) ||
                  sc.toLowerCase().contains(cName)) {
                matchedSubCity = sc;
                break;
              }
            }
          }
        }
      }

      if (matchedRegion == null) {
        if (mounted) {
          setState(() {
            _error = 'Could not identify your region. You can continue without sharing your location.';
            _useDeviceLocation = false;
            _isFetchingLocation = false;
          });
        }
        return;
      }

      if (mounted) {
        setState(() {
          _selectedRegion = matchedRegion;
          _selectedSubCity = matchedSubCity;
          _isFetchingLocation = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = Api.userMessage(
            e,
            fallback: 'Could not detect your location. You can continue without sharing it.',
          );
          _useDeviceLocation = false;
          _isFetchingLocation = false;
        });
      }
    }
  }

  Widget _buildHeader(double height) {
    final loc = AppLocalizations.of(context);
    final logoSize = (height * 0.46).clamp(64.0, 104.0).toDouble();

    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          child: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, size: 22),
            color: ZegaTheme.white,
            onPressed: () => Navigator.of(context).pop(),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            tooltip: loc.back,
          ),
        ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'ZEGA-ALERT',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 10),
              ClipOval(
                child: Image.asset(
                  'assets/images/logo.png',
                  width: logoSize,
                  height: logoSize,
                  fit: BoxFit.contain,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRegistrationForm(AppLocalizations loc) {
    return Form(
      key: _formKey,
      onChanged: () => setState(() {}),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Full Name
          ZegaTextField(
            controller: _nameController,
            enabled: !_verificationPending && !_verificationComplete,
            focusNode: _nameFocus,
            label: loc.fullName,
            hint: 'Enter your full name',
            prefixIcon: Icons.person_outline,
            textInputAction: TextInputAction.next,
            validator: _validateName,
            onFieldSubmitted: (_) => _phoneFocus.requestFocus(),
            autofocus: false,
          ),
          const SizedBox(height: ZegaTheme.space20),

          // Phone Number
          ZegaPhoneField(
            controller: _phoneController,
            enabled: !_verificationPending && !_verificationComplete,
            focusNode: _phoneFocus,
            label: loc.phone,
            hint: '911 234 567',
            defaultCountryCode: '+251',
            countryCodes: const ['+251'],
            validator: _validatePhone,
            onFieldSubmitted: (_) => _emailFocus.requestFocus(),
          ),
          const SizedBox(height: ZegaTheme.space20),

          // Email remains required as a contact and account recovery address.
          ZegaTextField(
            controller: _emailController,
            enabled: !_verificationPending && !_verificationComplete,
            focusNode: _emailFocus,
            label: 'Email',
            hint: 'your@email.com',
            prefixIcon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            validator: _validateEmail,
          ),
          TextButton(
            onPressed: _verificationComplete || _verificationCodeSent
                ? null
                : () => setState(() {
                    _useEmailForOtp = !_useEmailForOtp;
                    _error = '';
                  }),
            child: Text(
              _useEmailForOtp ? 'Use phone instead' : 'Use email instead',
            ),
          ),
          const SizedBox(height: ZegaTheme.space20),

          // Password
          ZegaPasswordField(
            controller: _passwordController,
            enabled: !_verificationPending && !_verificationComplete,
            focusNode: _passwordFocus,
            label: loc.password,
            hint: 'Create a strong password',
            textInputAction: TextInputAction.next,
            validator: _validatePassword,
          ),
          const SizedBox(height: ZegaTheme.space20),

          // Confirm Password
          ZegaPasswordField(
            controller: _confirmPasswordController,
            enabled: !_verificationPending && !_verificationComplete,
            focusNode: _confirmPasswordFocus,
            label: 'Confirm Password',
            hint: 'Re-enter your password',
            textInputAction: TextInputAction.done,
            validator: _validateConfirmPassword,
            onFieldSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: ZegaTheme.space20),

          // Location sharing is optional; the account can be created without it.
          _buildLocationCheckbox(),
          const SizedBox(height: ZegaTheme.space16),

          // Terms & Privacy Policy Checkbox
          _buildTermsCheckbox(),

          // Error Message
          if (_error.isNotEmpty) ...[
            const SizedBox(height: ZegaTheme.space16),
            _buildErrorBanner(),
          ],

          const SizedBox(height: ZegaTheme.space24),

          // Create Account Button
          ZegaPrimaryButton(
            label: _verificationPending
                ? 'Resend Verification Code'
                : _verificationComplete
                ? 'Finish Sign In'
                : 'Create Account',
            onPressed: _isLoading ? null : _submit,
            isLoading: _isLoading,
            height: 56,
            borderRadius: 28,
          ),
        ],
      ),
    );
  }

  Widget _buildLocationCheckbox() {
    return Material(
      color: Colors.transparent,
      child: CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _useDeviceLocation,
        onChanged: _isFetchingLocation ? null : _onToggleUseLocation,
        activeColor: ZegaTheme.primaryNavy,
        title: Text(
          'Use my current location',
          style: ZegaTheme.bodyMedium.copyWith(
            fontWeight: FontWeight.w600,
            color: ZegaTheme.mainText,
          ),
        ),
        subtitle: Text(
          'With your permission, we will use it to identify your region.',
          style: ZegaTheme.bodySmall.copyWith(color: ZegaTheme.secondaryText),
        ),
        secondary: _isFetchingLocation
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : null,
      ),
    );
  }

  Widget _buildTermsCheckbox() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ZegaTheme.space4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Checkbox(
            value: _acceptedTerms,
            onChanged: (bool? value) {
              setState(() => _acceptedTerms = value ?? false);
            },
            activeColor: ZegaTheme.primaryNavy,
            checkColor: ZegaTheme.white,
            side: BorderSide(
              color: _acceptedTerms
                  ? ZegaTheme.primaryNavy
                  : ZegaTheme.inputBorder,
              width: 1.5,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ZegaTheme.radiusSmall),
            ),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: ZegaTheme.space4),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _acceptedTerms = !_acceptedTerms),
              child: RichText(
                text: TextSpan(
                  style: ZegaTheme.bodySmall.copyWith(height: 1.5),
                  children: [
                    const TextSpan(text: 'I agree to the '),
                    TextSpan(
                      text: 'Terms of Service',
                      style: ZegaTheme.bodySmall.copyWith(
                        color: ZegaTheme.secondaryBlue,
                        decoration: TextDecoration.underline,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const TextSpan(text: ' and '),
                    TextSpan(
                      text: 'Privacy Policy',
                      style: ZegaTheme.bodySmall.copyWith(
                        color: ZegaTheme.secondaryBlue,
                        decoration: TextDecoration.underline,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const TextSpan(text: '.'),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner() {
    return Container(
      padding: const EdgeInsets.all(ZegaTheme.space16),
      decoration: BoxDecoration(
        color: ZegaTheme.mainText.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(ZegaTheme.radiusMedium),
        border: Border.all(color: ZegaTheme.mainText.withValues(alpha: 0.1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: ZegaTheme.mainText,
            size: 20,
          ),
          const SizedBox(width: ZegaTheme.space12),
          Expanded(
            child: Text(
              _error,
              style: ZegaTheme.bodyMedium.copyWith(
                color: ZegaTheme.mainText,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginNavigation(AppLocalizations loc) {
    return ZegaAuthNavigation(
      label: 'Already have an account?',
      actionLabel: 'Sign In',
      onActionPressed: _navigateToLogin,
      labelStyle: ZegaTheme.bodyMedium.copyWith(color: Colors.white70),
      actionStyle: ZegaTheme.labelLarge.copyWith(
        fontWeight: FontWeight.w600,
        color: ZegaTheme.warningAmber,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);

    return ZegaAuthScreen(
      backgroundColor: ZegaTheme.primaryNavy,
      resizeToAvoidBottomInset: true,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: SlideTransition(
          position: _slideAnimation,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isKeyboardOpen =
                  MediaQuery.of(context).viewInsets.bottom > 100;
              final heroHeight =
                  (constraints.maxHeight * (isKeyboardOpen ? 0.22 : 0.37))
                      .clamp(
                        isKeyboardOpen ? 104.0 : 170.0,
                        isKeyboardOpen ? 145.0 : 280.0,
                      )
                      .toDouble();

              return Column(
                children: [
                  SizedBox(height: heroHeight, child: _buildHeader(heroHeight)),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      decoration: const BoxDecoration(
                        color: ZegaTheme.white,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(24),
                        ),
                      ),
                      child: SingleChildScrollView(
                        physics: const ClampingScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          20,
                          26,
                          20,
                          isKeyboardOpen ? 16 : 24,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Create Account',
                              textAlign: TextAlign.center,
                              style: ZegaTheme.headlineSmall.copyWith(
                                color: ZegaTheme.primaryNavy,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Register to access ZEGA-ALERT services.',
                              textAlign: TextAlign.center,
                              style: ZegaTheme.bodySmall.copyWith(
                                color: ZegaTheme.secondaryText,
                              ),
                            ),
                            const SizedBox(height: 22),
                            _buildRegistrationForm(loc),
                            const SizedBox(height: 16),
                            _buildLoginNavigation(loc),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
