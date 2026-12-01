import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../data/company/company_data.dart';
import 'company_controller.dart';

class CadastroOperacionalScreen extends ConsumerStatefulWidget {
  const CadastroOperacionalScreen({super.key});

  @override
  ConsumerState<CadastroOperacionalScreen> createState() =>
      _CadastroOperacionalScreenState();
}

class _CadastroOperacionalScreenState
    extends ConsumerState<CadastroOperacionalScreen> {
  final _respCtrl = TextEditingController();
  final _cargoCtrl = TextEditingController();
  final _telCtrl = TextEditingController();
  final _licNumCtrl = TextEditingController();
  final _licValCtrl = TextEditingController();
  final _placaCtrl = TextEditingController();
  final _modeloCtrl = TextEditingController();
  final _motNomeCtrl = TextEditingController();
  final _motCpfCtrl = TextEditingController();
  final _destNomeCtrl = TextEditingController();
  final _destCnpjCtrl = TextEditingController();
  final _destLicCtrl = TextEditingController();

  bool _preenchido = false;
  bool _salvando = false;

  @override
  void dispose() {
    _respCtrl.dispose();
    _cargoCtrl.dispose();
    _telCtrl.dispose();
    _licNumCtrl.dispose();
    _licValCtrl.dispose();
    _placaCtrl.dispose();
    _modeloCtrl.dispose();
    _motNomeCtrl.dispose();
    _motCpfCtrl.dispose();
    _destNomeCtrl.dispose();
    _destCnpjCtrl.dispose();
    _destLicCtrl.dispose();
    super.dispose();
  }

  void _popular(CadastroOperacionalData data) {
    if (_preenchido) return;
    _preenchido = true;
    _respCtrl.text = data.responsavelTecnico;
    _cargoCtrl.text = data.cargoResponsavel;
    _telCtrl.text = data.telefoneOperacional;
    _licNumCtrl.text = data.licencaAmbientalNumero;
    _licValCtrl.text = data.licencaAmbientalValidade ?? '';
    if (data.frota.isNotEmpty) {
      _placaCtrl.text = data.frota.first['placa'] ?? '';
      _modeloCtrl.text = data.frota.first['modelo'] ?? '';
    }
    if (data.motoristas.isNotEmpty) {
      _motNomeCtrl.text = data.motoristas.first['nome'] ?? '';
      _motCpfCtrl.text = data.motoristas.first['cpf'] ?? '';
    }
    _destNomeCtrl.text = data.destinadorNome;
    _destCnpjCtrl.text = data.destinadorCnpj;
    _destLicCtrl.text = data.destinadorLicenca;
  }

  @override
  Widget build(BuildContext context) {
    final asyncDados = ref.watch(cadastroOperacionalProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Cadastro operacional e MTR')),
      body: asyncDados.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  err is ApiException
                      ? err.mensagem
                      : 'Não foi possível carregar o cadastro operacional.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () => ref.invalidate(cadastroOperacionalProvider),
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        ),
        data: (data) {
          _popular(data);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              _StatusMtrCard(data: data),
              const SizedBox(height: 16),
              _SecaoCard(
                titulo: 'Responsável técnico e licença ambiental',
                children: [
                  TextField(
                    key: const Key('cad_op_responsavel'),
                    controller: _respCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Responsável técnico',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _cargoCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Cargo / registro profissional',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('cad_op_telefone'),
                    controller: _telCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Telefone operacional',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('cad_op_licenca_num'),
                    controller: _licNumCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Número da licença ambiental (LO)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('cad_op_licenca_val'),
                    controller: _licValCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Validade da licença (AAAA-MM-DD)',
                      hintText: '2027-12-31',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _SecaoCard(
                titulo: 'Transporte (frota e motorista)',
                children: [
                  TextField(
                    key: const Key('cad_op_placa'),
                    controller: _placaCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Placa do veículo principal',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _modeloCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Modelo do veículo',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('cad_op_motorista'),
                    controller: _motNomeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nome do motorista principal',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _motCpfCtrl,
                    decoration: const InputDecoration(
                      labelText: 'CPF do motorista',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _SecaoCard(
                titulo: 'Destinador final',
                children: [
                  TextField(
                    key: const Key('cad_op_dest_nome'),
                    controller: _destNomeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Razão social do destinador',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _destCnpjCtrl,
                    decoration: const InputDecoration(
                      labelText: 'CNPJ do destinador',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('cad_op_dest_lic'),
                    controller: _destLicCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Licença ambiental do destinador',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                key: const Key('cad_op_salvar_btn'),
                onPressed: _salvando ? null : _salvar,
                icon: _salvando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_outlined),
                label: const Text('Salvar cadastro operacional'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    try {
      final frota = _placaCtrl.text.trim().isEmpty
          ? const <Map<String, String>>[]
          : [
              {
                'placa': _placaCtrl.text.trim(),
                'modelo': _modeloCtrl.text.trim(),
              },
            ];
      final motoristas = _motNomeCtrl.text.trim().isEmpty
          ? const <Map<String, String>>[]
          : [
              {
                'nome': _motNomeCtrl.text.trim(),
                'cpf': _motCpfCtrl.text.trim(),
              },
            ];
      final res = await ref
          .read(companyRepositoryProvider)
          .salvarCadastroOperacional({
            'responsavel_tecnico': _respCtrl.text.trim(),
            'cargo_responsavel': _cargoCtrl.text.trim(),
            'telefone_operacional': _telCtrl.text.trim(),
            'licenca_ambiental_numero': _licNumCtrl.text.trim(),
            'licenca_ambiental_validade': _licValCtrl.text.trim(),
            'frota': frota,
            'motoristas': motoristas,
            'destinador_nome': _destNomeCtrl.text.trim(),
            'destinador_cnpj': _destCnpjCtrl.text.trim(),
            'destinador_licenca': _destLicCtrl.text.trim(),
          });
      ref.invalidate(cadastroOperacionalProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.pronto
                ? 'Cadastro salvo! MTR pronto para emissão formal.'
                : 'Cadastro salvo. Ainda há ${res.pendencias.length} pendência(s) para MTR formal.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is ApiException
                ? error.mensagem
                : 'Não foi possível salvar o cadastro operacional.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }
}

class _StatusMtrCard extends StatelessWidget {
  const _StatusMtrCard({required this.data});

  final CadastroOperacionalData data;

  @override
  Widget build(BuildContext context) {
    final pronto = data.pronto;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: pronto ? AppColors.successSoft : AppColors.warningSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: pronto ? AppColors.primary : AppColors.warningText,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                pronto
                    ? Icons.verified_outlined
                    : Icons.warning_amber_rounded,
                color: pronto ? AppColors.successText : AppColors.warningText,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  pronto
                      ? 'MTR pronto para emissão formal'
                      : 'MTR em modo rascunho (${data.pendencias.length} pendência${data.pendencias.length == 1 ? '' : 's'})',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: pronto
                        ? AppColors.successText
                        : AppColors.warningText,
                  ),
                ),
              ),
            ],
          ),
          if (!pronto && data.pendencias.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final p in data.pendencias)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '• $p',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.warningText,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _SecaoCard extends StatelessWidget {
  const _SecaoCard({required this.titulo, required this.children});

  final String titulo;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: AppColors.border),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            titulo,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );
}
