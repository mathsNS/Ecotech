import 'package:flutter/material.dart';

class JanelaFuncionamento {
  const JanelaFuncionamento({
    required this.diaSemana,
    required this.inicio,
    required this.fim,
  });

  factory JanelaFuncionamento.fromJson(Map<String, dynamic> json) =>
      JanelaFuncionamento(
        diaSemana: (json['dia_semana'] as num?)?.toInt() ?? 0,
        inicio: json['inicio'] as String? ?? '08:00',
        fim: json['fim'] as String? ?? '18:00',
      );

  /// 0 = segunda .. 6 = domingo (padrao Python weekday()).
  final int diaSemana;
  final String inicio;
  final String fim;

  Map<String, dynamic> toJson() => {
    'dia_semana': diaSemana,
    'inicio': inicio,
    'fim': fim,
  };
}

class ScheduleValidator {
  ScheduleValidator._();

  static const List<JanelaFuncionamento> padraoComercial = [
    JanelaFuncionamento(diaSemana: 0, inicio: '08:00', fim: '18:00'),
    JanelaFuncionamento(diaSemana: 1, inicio: '08:00', fim: '18:00'),
    JanelaFuncionamento(diaSemana: 2, inicio: '08:00', fim: '18:00'),
    JanelaFuncionamento(diaSemana: 3, inicio: '08:00', fim: '18:00'),
    JanelaFuncionamento(diaSemana: 4, inicio: '08:00', fim: '18:00'),
    JanelaFuncionamento(diaSemana: 5, inicio: '08:00', fim: '12:00'),
  ];

  static const List<JanelaFuncionamento> segundaASextaComercial = [
    JanelaFuncionamento(diaSemana: 0, inicio: '09:00', fim: '18:00'),
    JanelaFuncionamento(diaSemana: 1, inicio: '09:00', fim: '18:00'),
    JanelaFuncionamento(diaSemana: 2, inicio: '09:00', fim: '18:00'),
    JanelaFuncionamento(diaSemana: 3, inicio: '09:00', fim: '18:00'),
    JanelaFuncionamento(diaSemana: 4, inicio: '09:00', fim: '18:00'),
  ];

  static const List<JanelaFuncionamento> todosOsDiasShopping = [
    JanelaFuncionamento(diaSemana: 0, inicio: '10:00', fim: '20:00'),
    JanelaFuncionamento(diaSemana: 1, inicio: '10:00', fim: '20:00'),
    JanelaFuncionamento(diaSemana: 2, inicio: '10:00', fim: '20:00'),
    JanelaFuncionamento(diaSemana: 3, inicio: '10:00', fim: '20:00'),
    JanelaFuncionamento(diaSemana: 4, inicio: '10:00', fim: '20:00'),
    JanelaFuncionamento(diaSemana: 5, inicio: '10:00', fim: '20:00'),
    JanelaFuncionamento(diaSemana: 6, inicio: '12:00', fim: '18:00'),
  ];

  static int _pythonWeekday(DateTime date) => date.weekday - 1;

  static int _minutos(String hhmm) {
    final partes = hhmm.split(':');
    final h = int.tryParse(partes.first) ?? 0;
    final m = partes.length > 1 ? int.tryParse(partes[1]) ?? 0 : 0;
    return h * 60 + m;
  }

  static bool diaPermitido(
    DateTime date, {
    required bool domiciliar,
    List<JanelaFuncionamento> janelasPonto = const [],
  }) {
    final dia = _pythonWeekday(date);
    if (domiciliar) return dia != 6;
    final lista = janelasPonto.isEmpty ? padraoComercial : janelasPonto;
    return lista.any((j) => j.diaSemana == dia);
  }

  static String? validarJanela({
    required DateTime data,
    required TimeOfDay inicio,
    required TimeOfDay fim,
    required bool domiciliar,
    List<JanelaFuncionamento> janelasPonto = const [],
  }) {
    final iniMin = inicio.hour * 60 + inicio.minute;
    final fimMin = fim.hour * 60 + fim.minute;
    if (fimMin <= iniMin) {
      return 'O horário final deve ser posterior ao inicial.';
    }
    final dia = _pythonWeekday(data);
    if (domiciliar) {
      if (dia == 6) {
        return 'Coleta domiciliar não está disponível aos domingos.';
      }
      final maxFim = dia == 5 ? 12 * 60 : 18 * 60;
      if (iniMin < 8 * 60 || fimMin > maxFim) {
        return dia == 5
            ? 'Aos sábados a coleta domiciliar atende das 08:00 às 12:00.'
            : 'Coleta domiciliar atende de segunda a sexta das 08:00 às 18:00.';
      }
      return null;
    }

    final lista = janelasPonto.isEmpty ? padraoComercial : janelasPonto;
    final doDia = lista.where((j) => j.diaSemana == dia).toList();
    if (doDia.isEmpty) {
      return 'O ponto de coleta não funciona no dia selecionado.';
    }
    for (final j in doDia) {
      if (iniMin >= _minutos(j.inicio) && fimMin <= _minutos(j.fim)) {
        return null;
      }
    }
    final faixas = doDia.map((j) => '${j.inicio}–${j.fim}').join(', ');
    return 'Horário fora do funcionamento do ponto ($faixas).';
  }
}
