import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/brand/brand.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/ai_personalization.dart';
import '../../data/services/account_ai_personalization_repository.dart';
import '../../../profile/domain/entities/driver_motor_profile.dart';
import '../../../profile/domain/entities/motor_model_catalog.dart';
import '../../data/services/ai_consent_storage.dart';
import '../../data/services/ai_service_factory.dart';
import '../../data/services/motor_oil_spec_resolver.dart';
import '../../domain/entities/maintenance_motor_catalog.dart';
import '../../domain/entities/oil_specification.dart';
import '../../domain/services/ai_service.dart';
import '../content/motor_care_content.dart';
import '../widgets/ai_orb.dart';

/// Halaman asisten perawatan motor dengan chat AI.
class AiAssistantPage extends StatefulWidget {
  const AiAssistantPage({
    super.key,
    this.motor,
    this.profile,
    this.aiService,
    this.consentStorage,
    this.modelCatalog,
    this.initialOilSpecification,
    this.personalizationRepository,
    this.accountUserId,
  });

  final MaintenanceMotor? motor;
  final DriverMotorProfile? profile;
  final AiService? aiService;
  final AiConsentStorage? consentStorage;
  final MotorModelCatalog? modelCatalog;
  final OilSpecification? initialOilSpecification;
  final AccountAiPersonalizationRepository? personalizationRepository;
  final String? accountUserId;

  @override
  State<AiAssistantPage> createState() => _AiAssistantPageState();
}

class _TypingDots extends StatefulWidget {
  const _TypingDots({required this.color, required this.reduceMotion});
  final Color color;
  final bool reduceMotion;

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (!widget.reduceMotion) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant _TypingDots oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduceMotion) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, child) => Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(3, (i) {
        final phase = (_controller.value * 3 - i).clamp(0.0, 1.0);
        final opacity = widget.reduceMotion ? 1.0 : .35 + .65 * phase;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Opacity(
            opacity: opacity,
            child: Text(
              '●',
              style: TextStyle(color: widget.color, fontSize: 9),
            ),
          ),
        );
      }),
    ),
  );
}

class _AiAssistantPageState extends State<AiAssistantPage> {
  final _inputController = TextEditingController();
  final _focusNode = FocusNode();
  final _scrollController = ScrollController();

  late final AiService _aiService;
  late final AiConsentStorage _consentStorage;
  late final MotorOilSpecResolver _oilSpecResolver;

  final List<AiChatMessage> _chatHistory = [];
  bool _isLoading = false;
  bool _aiUnavailable = false;
  String? _errorMessage;
  String? _lastFailedQuestion;
  bool _showLatestButton = false;

  OilSpecification? _oilSpecification;
  AiPersonalization _personalization = AiPersonalization.defaults;

  @override
  void initState() {
    super.initState();
    _aiService = widget.aiService ?? AiServiceFactory.createDefault();
    _consentStorage = widget.consentStorage ?? const LocalAiConsentStorage();
    _oilSpecResolver = MotorOilSpecResolver(catalog: widget.modelCatalog);
    _scrollController.addListener(_handleScroll);
    _loadPersonalization();

    final motorSpec = widget.motor?.oilSpec;
    _oilSpecification =
        widget.initialOilSpecification ??
        (motorSpec?.verified == true ? motorSpec : null);

    if (_oilSpecification == null && widget.profile != null) {
      _resolveOilSpecification();
    }
  }

  Future<void> _loadPersonalization() async {
    final repository = widget.personalizationRepository;
    final userId = widget.accountUserId;
    if (repository == null || userId == null) return;
    try {
      final preferences = await repository.load(userId);
      if (mounted) setState(() => _personalization = preferences);
    } catch (_) {
      // AI tetap bisa dipakai dengan preferensi default jika cloud gagal.
    }
  }

  Future<void> _showPersonalizationDialog() async {
    final repository = widget.personalizationRepository;
    final userId = widget.accountUserId;
    if (repository == null || userId == null) {
      _showSnackbar(
        'Personalisasi tersimpan lintas perangkat hanya tersedia saat masuk ke akun.',
      );
      return;
    }
    final nameController = TextEditingController(
      text: _personalization.assistantName,
    );
    var style = _personalization.style;
    var length = _personalization.responseLength;
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Personalisasi PitMate'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                maxLength: 24,
                decoration: const InputDecoration(labelText: 'Nama asisten'),
              ),
              DropdownButtonFormField<AiResponseStyle>(
                initialValue: style,
                decoration: const InputDecoration(labelText: 'Gaya bicara'),
                items: const [
                  DropdownMenuItem(
                    value: AiResponseStyle.casual,
                    child: Text('Santai'),
                  ),
                  DropdownMenuItem(
                    value: AiResponseStyle.formal,
                    child: Text('Formal'),
                  ),
                ],
                onChanged: (value) =>
                    setDialogState(() => style = value ?? style),
              ),
              DropdownButtonFormField<AiResponseLength>(
                initialValue: length,
                decoration: const InputDecoration(labelText: 'Panjang jawaban'),
                items: const [
                  DropdownMenuItem(
                    value: AiResponseLength.concise,
                    child: Text('Ringkas'),
                  ),
                  DropdownMenuItem(
                    value: AiResponseLength.detailed,
                    child: Text('Lebih terperinci'),
                  ),
                ],
                onChanged: (value) =>
                    setDialogState(() => length = value ?? length),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'reset'),
              child: const Text('Hapus personalisasi'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, 'save'),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    final enteredName = nameController.text.trim();
    nameController.dispose();
    if (!mounted || action == null) return;
    try {
      if (action == 'reset') {
        await repository.reset(userId);
        if (mounted) {
          setState(() => _personalization = AiPersonalization.defaults);
        }
      } else {
        final name = enteredName;
        if (name.isEmpty) {
          _showSnackbar('Nama asisten tidak boleh kosong.');
          return;
        }
        final updated = AiPersonalization(
          assistantName: name.length > 24 ? name.substring(0, 24) : name,
          style: style,
          responseLength: length,
        );
        await repository.save(userId, updated);
        if (mounted) setState(() => _personalization = updated);
      }
    } catch (_) {
      _showSnackbar(
        'Personalisasi gagal disimpan. Periksa koneksi lalu coba lagi.',
      );
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final nearBottom =
        _scrollController.position.maxScrollExtent -
            _scrollController.position.pixels <
        100;
    if (nearBottom && _showLatestButton && mounted) {
      setState(() => _showLatestButton = false);
    }
  }

  void _scrollToLatest() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
    setState(() => _showLatestButton = false);
  }

  void _scheduleChatScroll() {
    final shouldFollow =
        !_scrollController.hasClients ||
        _scrollController.position.maxScrollExtent -
                _scrollController.position.pixels <
            100;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      if (shouldFollow) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      } else {
        setState(() => _showLatestButton = true);
      }
    });
  }

  Future<void> _resolveOilSpecification() async {
    final profile = widget.profile;
    if (profile == null) return;
    final resolved = await _oilSpecResolver.resolve(
      brand: profile.brand,
      model: profile.model,
    );
    if (!mounted) return;
    final spec = resolved;
    if (spec != null) {
      setState(() => _oilSpecification = spec);
    }
  }

  Future<void> _handleAskQuestion([
    String? presetQuestion,
    bool isRetry = false,
  ]) async {
    if (_isLoading) return;

    final question = (presetQuestion ?? _inputController.text).trim();
    if (question.isEmpty) return;

    if (question.length > 500) {
      _showSnackbar('Pertanyaan melebihi batas 500 karakter.');
      return;
    }

    final hasConsent = await _consentStorage.hasConsent();
    if (!hasConsent) {
      if (!mounted) return;
      final agreed = await _showConsentDialog();
      if (!agreed) return;
      await _consentStorage.setConsent(true);
    }

    if (!mounted) return;

    if (presetQuestion == null) {
      _inputController.clear();
    }

    final historyMessages = List<AiChatMessage>.of(_chatHistory);
    if (isRetry &&
        historyMessages.isNotEmpty &&
        historyMessages.last.role == AiChatRole.user &&
        historyMessages.last.content == question) {
      historyMessages.removeLast();
    }
    final historyBefore = historyMessages.length > 6
        ? historyMessages.sublist(historyMessages.length - 6)
        : historyMessages;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _lastFailedQuestion = null;
      if (!isRetry) {
        _chatHistory.add(
          AiChatMessage(role: AiChatRole.user, content: question),
        );
      }
    });
    _scheduleChatScroll();

    try {
      final installId = await _consentStorage.getOrCreateInstallId();
      final motorSpec = _oilSpecification;
      final isVerified = motorSpec != null && motorSpec.verified;

      final request = AiOilRequest(
        installId: installId,
        question: question,
        motor: AiMotorContext(
          id:
              widget.motor?.id ??
              widget.profile?.maintenanceMotorId ??
              'motor-pengguna',
          name:
              widget.motor?.name ??
              (widget.profile != null
                  ? '${widget.profile!.brand} ${widget.profile!.model}'
                  : 'Motor Saya'),
          oilSpec: isVerified
              ? AiOilSpecContext.fromOilSpecification(motorSpec)
              : null,
        ),
        history: historyBefore,
        reference: MotorCareContent.aiReferenceText,
        personalization: _personalization,
      );

      final response = await _aiService.askOilGuide(request);

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _chatHistory.add(
          AiChatMessage(role: AiChatRole.assistant, content: response.answer),
        );
      });
      _scheduleChatScroll();
    } on AiServiceException catch (e) {
      if (!mounted) return;
      if (e.code == 'ai_unconfigured') {
        setState(() {
          _isLoading = false;
          _aiUnavailable = true;
          _chatHistory.removeLast();
        });
        return;
      }
      setState(() {
        _isLoading = false;
        _errorMessage = e.code == 'network_error'
            ? 'Koneksi sedang offline. Periksa internet kamu lalu coba lagi.'
            : e.message;
        _lastFailedQuestion = question;
      });
      _scheduleChatScroll();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Tidak dapat menghubungi layanan AI. Silakan coba lagi.';
        _lastFailedQuestion = question;
      });
    }
  }

  Future<bool> _showConsentDialog() async {
    final colors = RawatinColors.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: colors.surface,
        title: Semantics(
          label: '${_personalization.assistantName}, asisten AI Rawatin',
          header: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                label: '${_personalization.assistantName}, asisten AI Rawatin',
                image: true,
                child: AiOrb(size: 32),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  Brand.assistantConsentTitle,
                  style: AppType.cardTitle,
                ),
              ),
            ],
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              Brand.assistantConsentLead,
              style: TextStyle(
                color: colors.inkSoft,
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surfaceSoft,
                borderRadius: BorderRadius.circular(AppRadii.sm),
                border: Border.all(color: colors.line),
              ),
              child: Row(
                children: [
                  const Icon(AppIcons.lock, size: 16, color: AppPalette.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      Brand.assistantConsentPrivacy,
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 11.5,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Setuju & Tanya'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _showSnackbar(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = RawatinColors.of(context);

    return Scaffold(
      backgroundColor: colors.canvas,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(AppIcons.arrowBack, color: colors.ink),
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Kembali',
        ),
        titleSpacing: 0,
        title: Semantics(
          label: '${_personalization.assistantName}, asisten AI Rawatin',
          header: true,
          child: Row(
            children: [
              Semantics(
                label: '${_personalization.assistantName}, asisten AI Rawatin',
                image: true,
                child: const AiOrb(size: 40),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _personalization.assistantName,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.cardTitle,
                    ),
                    Text(
                      Brand.assistantDescriptor,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.inkSoft, fontSize: 11),
                    ),
                    Text(
                      'Menjawab untuk: ${widget.motor?.name ?? (widget.profile == null ? 'motormu' : '${widget.profile!.brand} ${widget.profile!.model}')}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.inkSoft, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Menu percakapan',
            onSelected: (value) {
              if (value == 'restart') _restartConversation();
              if (value == 'personalize') _showPersonalizationDialog();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'restart',
                child: Text('Mulai ulang percakapan'),
              ),
              PopupMenuItem(
                value: 'personalize',
                child: Text('Personalisasi PitMate'),
              ),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: colors.line, height: 1),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _aiUnavailable
                  ? _buildUnavailable(colors)
                  : Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        SingleChildScrollView(
                          controller: _scrollController,
                          padding: EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.xxxl +
                                MediaQuery.viewInsetsOf(context).bottom,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 720),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildAssistantHeader(colors),
                                  if (_chatHistory.isEmpty)
                                    const SizedBox(height: AppSpacing.md),
                                  _chatContent(colors),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (_showLatestButton)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: FilledButton.tonalIcon(
                              onPressed: _scrollToLatest,
                              icon: const Icon(AppIcons.arrowDown, size: 18),
                              label: const Text('Ke pesan terbaru'),
                            ),
                          ),
                      ],
                    ),
            ),
            if (!_aiUnavailable) _buildInputBar(colors),
          ],
        ),
      ),
    );
  }

  void _restartConversation() {
    setState(() {
      _chatHistory.clear();
      _errorMessage = null;
      _lastFailedQuestion = null;
      _inputController.clear();
      _showLatestButton = false;
    });
    _scrollToLatest();
  }

  Widget _buildUnavailable(RawatinColors colors) {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: colors.line),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              label: '${_personalization.assistantName}, asisten AI Rawatin',
              image: true,
              child: AiOrb(size: 48),
            ),
            const SizedBox(height: 10),
            Text(
              '${Brand.assistantDescriptor} belum dikonfigurasi.',
              style: AppType.cardTitle,
            ),
            const SizedBox(height: 6),
            Text(
              'Panduan perawatan di atas tetap bisa kamu baca kapan saja.',
              style: TextStyle(color: colors.inkSoft, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAssistantHeader(RawatinColors colors) {
    if (_chatHistory.isNotEmpty) return const SizedBox.shrink();

    final spec = _oilSpecification;
    final verified = spec?.verified == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 8),
          child: Text(
            'Halo, aku ${_personalization.assistantName}, asisten AI Rawatin. Tanya apa saja soal perawatan motormu.',
            style: AppType.chatBody.copyWith(
              color: colors.ink,
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(color: colors.line),
            boxShadow: [
              BoxShadow(
                color: colors.shadow,
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Spesifikasi oli motor ini',
                      style: AppType.cardTitle.copyWith(color: colors.ink),
                    ),
                  ),
                  if (verified)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.safeSoft,
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(AppIcons.verified, size: 15, color: colors.safe),
                          const SizedBox(width: 5),
                          Text(
                            'Terverifikasi',
                            style: TextStyle(
                              color: colors.safe,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              if (verified) ...[
                Wrap(
                  spacing: 18,
                  runSpacing: 4,
                  children: [
                    _specValue(colors, 'SAE', spec!.sae),
                    _specValue(colors, 'JASO', _jasoCode(spec.jaso)),
                    _specValue(
                      colors,
                      'Kapasitas',
                      formatIndonesianDecimal(spec.volume),
                    ),
                  ],
                ),
              ] else
                Text(
                  'Cek buku manual motor kamu untuk spesifikasi yang tepat.',
                  style: TextStyle(
                    color: colors.inkSoft,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _specValue(RawatinColors colors, String label, String value) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: TextStyle(color: colors.muted, fontSize: 12)),
      const SizedBox(width: 5),
      Text(
        value,
        style: TextStyle(
          color: colors.ink,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );

  String _jasoCode(String value) => value
      .replaceFirst(RegExp(r'^\s*JASO\s+', caseSensitive: false), '')
      .trim();

  Widget _chatContent(RawatinColors colors) {
    if (_chatHistory.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final message in _chatHistory)
          _buildChatMessageBubble(colors, message),
        if (_isLoading) _buildTypingIndicator(colors),
        if (_errorMessage != null) _buildErrorMessage(colors),
      ],
    );
  }

  Widget _buildErrorMessage(RawatinColors colors) => Container(
    padding: const EdgeInsets.all(12),
    margin: const EdgeInsets.symmetric(vertical: 8),
    decoration: BoxDecoration(
      color: colors.dueSoft,
      borderRadius: BorderRadius.circular(AppRadii.sm),
      border: Border.all(color: colors.due.withValues(alpha: .3)),
    ),
    child: Row(
      children: [
        Icon(AppIcons.warning, color: colors.due, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _errorMessage!,
            style: TextStyle(color: colors.ink, fontSize: 13),
          ),
        ),
        if (_lastFailedQuestion != null)
          TextButton(
            onPressed: () => _handleAskQuestion(_lastFailedQuestion, true),
            child: const Text('Coba lagi'),
          ),
      ],
    ),
  );

  bool _hasSpecNumbers(String content) => RegExp(
    r'\b(?:SAE|JASO|\d+(?:[.,]\d+)?\s*(?:L|liter|km))\b',
    caseSensitive: false,
  ).hasMatch(content);

  Widget _buildChatMessageBubble(RawatinColors colors, AiChatMessage message) {
    final isUser = message.role == AiChatRole.user;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: isUser
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * .86,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isUser ? colors.primary : colors.surface,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isUser ? 18 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 18),
                ),
                border: isUser ? null : Border.all(color: colors.line),
              ),
              child: isUser
                  ? SelectableText(
                      message.content,
                      style: AppType.chatBody.copyWith(
                        color: colors.white,
                        height: 1.45,
                      ),
                    )
                  : SelectionArea(
                      child: _buildMarkdownText(message.content, colors.ink),
                    ),
            ),
          ),
          if (!isUser) ...[
            if (_hasSpecNumbers(message.content))
              Padding(
                padding: const EdgeInsets.only(top: 5, left: 4),
                child: Text(
                  'Cek juga buku manual motormu.',
                  style: TextStyle(color: colors.inkSoft, fontSize: 12),
                ),
              ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Salin jawaban',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: message.content),
                    );
                    if (mounted) _showSnackbar('Jawaban disalin.');
                  },
                  icon: Icon(AppIcons.copy, size: 18, color: colors.inkSoft),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInputBar(RawatinColors colors) => Container(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
    decoration: BoxDecoration(
      color: colors.surface,
      border: Border(top: BorderSide(color: colors.line)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_chatHistory.isEmpty && _inputController.text.isEmpty) ...[
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: MotorCareContent.sampleQuestions.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final question = MotorCareContent.sampleQuestions[index];
                return ActionChip(
                  label: Text(question, maxLines: 1),
                  onPressed: _isLoading
                      ? null
                      : () => _handleAskQuestion(question),
                  backgroundColor: colors.surfaceSoft,
                  side: BorderSide(color: colors.line),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  labelStyle: TextStyle(color: colors.inkSoft, fontSize: 11.5),
                  visualDensity: VisualDensity.compact,
                );
              },
            ),
          ),
          const SizedBox(height: 6),
        ],
        Padding(
          padding: EdgeInsets.only(bottom: 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              Brand.assistantDisclaimer,
              style: TextStyle(
                color: colors.inkSoft,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _inputController,
          builder: (context, value, child) => Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (value.text.length >= 400)
                      Padding(
                        padding: const EdgeInsets.only(right: 8, bottom: 3),
                        child: Text(
                          'Sisa ${500 - value.text.length} karakter',
                          style: TextStyle(color: colors.muted, fontSize: 10.5),
                        ),
                      ),
                    TextField(
                      controller: _inputController,
                      focusNode: _focusNode,
                      maxLength: 500,
                      minLines: 1,
                      maxLines: 4,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) {
                        if (!HardwareKeyboard.instance.isShiftPressed) {
                          _handleAskQuestion();
                        }
                      },
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: Brand.assistantInputHint,
                        semanticCounterText: Brand.assistantInputHint,
                        hintStyle: TextStyle(color: colors.inkSoft),
                        counterText: '',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        fillColor: colors.surfaceSoft,
                        filled: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                          borderSide: BorderSide(color: colors.line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                          borderSide: BorderSide(color: colors.line),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                          borderSide: BorderSide(
                            color: colors.primary,
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _isLoading || value.text.trim().isEmpty
                    ? null
                    : () => _handleAskQuestion(),
                icon: const Icon(AppIcons.send, size: 18),
                style: IconButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onAccent,
                  disabledBackgroundColor: colors.surfaceSoft,
                  disabledForegroundColor: colors.muted,
                  minimumSize: const Size(48, 48),
                  shape: const CircleBorder(),
                ),
                tooltip: 'Kirim pertanyaan',
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _buildTypingIndicator(RawatinColors colors) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(top: 4, bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18)
            .copyWith(bottomLeft: const Radius.circular(4)),
        border: Border.all(color: colors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TypingDots(
            color: colors.inkSoft,
            reduceMotion: MediaQuery.disableAnimationsOf(context),
          ),
          const SizedBox(width: 9),
          Text(
            '${_personalization.assistantName} sedang menyiapkan jawaban...',
            style: TextStyle(color: colors.muted, fontSize: 12),
          ),
        ],
      ),
    ),
  );

  Widget _buildMarkdownText(String text, Color color) {
    final paragraphs = text.split('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < paragraphs.length; i++)
          Padding(
            padding: EdgeInsets.only(
              bottom: i == paragraphs.length - 1 ? 0 : 5,
            ),
            child: _markdownParagraph(paragraphs[i], color),
          ),
      ],
    );
  }

  Widget _markdownParagraph(String line, Color color) {
    final trimmed = line.trimLeft();
    final bullet = trimmed.startsWith('- ') || trimmed.startsWith('* ');
    final numbered = RegExp(r'^\d+[.)]\s+').firstMatch(trimmed);
    final prefix = bullet ? '• ' : numbered?.group(0) ?? '';
    final content = bullet
        ? trimmed.substring(2)
        : numbered == null
        ? line
        : trimmed.substring(numbered.end);
    final spans = <TextSpan>[];
    final pattern = RegExp(r'\*\*(.+?)\*\*');
    var cursor = 0;
    for (final match in pattern.allMatches(content)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: content.substring(cursor, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(1),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      );
      cursor = match.end;
    }
    if (cursor < content.length) {
      spans.add(TextSpan(text: content.substring(cursor)));
    }
    return RichText(
      text: TextSpan(
        style: AppType.chatBody.copyWith(color: color),
        children: [
          TextSpan(text: prefix),
          ...spans,
        ],
      ),
    );
  }
}
