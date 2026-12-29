class PlansData {
  const PlansData({
    required this.currentPlan,
    required this.plans,
    required this.featureFlags,
    required this.demoEnvironment,
    this.gatewayActive = false,
    this.gatewayEnvironment = 'desabilitado',
    this.activeSubscriptionStatus,
  });

  factory PlansData.fromJson(Map<String, dynamic> json) {
    final assinatura = json['assinatura_atual'];
    return PlansData(
      currentPlan: json['plano_atual'] as String? ?? 'free',
      plans: (json['planos'] as List? ?? const [])
          .map(
            (item) => PlanData.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      featureFlags: Map<String, bool>.from(
        (json['feature_flags'] as Map?)?.map(
              (key, value) => MapEntry(key.toString(), value == true),
            ) ??
            const {},
      ),
      demoEnvironment: json['ambiente_demonstracao'] == true,
      gatewayActive: json['gateway_ativo'] == true,
      gatewayEnvironment:
          json['gateway_ambiente'] as String? ?? 'desabilitado',
      activeSubscriptionStatus: assinatura is Map
          ? assinatura['status'] as String?
          : null,
    );
  }

  final String currentPlan;
  final List<PlanData> plans;
  final Map<String, bool> featureFlags;
  final bool demoEnvironment;
  final bool gatewayActive;
  final String gatewayEnvironment;
  final String? activeSubscriptionStatus;
}

class PlanCheckoutData {
  const PlanCheckoutData({
    required this.planId,
    required this.planName,
    required this.monthlyPrice,
    required this.environment,
    required this.status,
    this.invoiceUrl,
    this.pixCopyPaste,
  });

  factory PlanCheckoutData.fromJson(Map<String, dynamic> json) {
    final raw = json['checkout'] is Map
        ? Map<String, dynamic>.from(json['checkout'] as Map)
        : json;
    return PlanCheckoutData(
      planId: raw['plano_id'] as String? ?? '',
      planName: raw['plano_nome'] as String? ?? '',
      monthlyPrice: (raw['valor_mensal'] as num?)?.toDouble() ?? 0,
      environment: raw['ambiente'] as String? ?? 'sandbox',
      status: raw['status'] as String? ?? 'pendente',
      invoiceUrl: raw['invoice_url'] as String?,
      pixCopyPaste: raw['pix_copia_cola'] as String?,
    );
  }

  final String planId;
  final String planName;
  final double monthlyPrice;
  final String environment;
  final String status;
  final String? invoiceUrl;
  final String? pixCopyPaste;
}

class PlanData {
  const PlanData({
    required this.id,
    required this.name,
    required this.monthlyPrice,
    required this.highlighted,
    required this.monthlyRequestLimit,
    required this.features,
    required this.featureFlags,
  });

  factory PlanData.fromJson(Map<String, dynamic> json) => PlanData(
    id: json['id'] as String? ?? '',
    name: json['nome'] as String? ?? '',
    monthlyPrice: (json['preco_mensal'] as num?)?.toDouble() ?? 0,
    highlighted: json['destaque'] == true,
    monthlyRequestLimit: (json['limite_solicitacoes_mes'] as num?)?.toInt(),
    features: List<String>.from(json['recursos'] as List? ?? const []),
    featureFlags: Map<String, bool>.from(
      (json['feature_flags'] as Map?)?.map(
            (key, value) => MapEntry(key.toString(), value == true),
          ) ??
          const {},
    ),
  );

  final String id;
  final String name;
  final double monthlyPrice;
  final bool highlighted;
  final int? monthlyRequestLimit;
  final List<String> features;
  final Map<String, bool> featureFlags;
}
