import 'package:ecotech_mobile/core/utils/schedule_validator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Coleta domiciliar bloqueia domingo e horários fora da janela comercial', () {
    // 2026-12-07 = segunda, 2026-12-12 = sabado, 2026-12-13 = domingo
    expect(
      ScheduleValidator.diaPermitido(DateTime(2026, 12, 7), domiciliar: true),
      isTrue,
    );
    expect(
      ScheduleValidator.diaPermitido(DateTime(2026, 12, 13), domiciliar: true),
      isFalse,
    );
    expect(
      ScheduleValidator.validarJanela(
        data: DateTime(2026, 12, 7),
        inicio: const TimeOfDay(hour: 9, minute: 0),
        fim: const TimeOfDay(hour: 11, minute: 0),
        domiciliar: true,
      ),
      isNull,
    );
    expect(
      ScheduleValidator.validarJanela(
        data: DateTime(2026, 12, 12),
        inicio: const TimeOfDay(hour: 11, minute: 0),
        fim: const TimeOfDay(hour: 13, minute: 0),
        domiciliar: true,
      ),
      contains('08:00 às 12:00'),
    );
  });

  test('Ponto de coleta respeita horário configurado pela empresa', () {
    const janelas = [
      JanelaFuncionamento(diaSemana: 6, inicio: '12:00', fim: '18:00'),
    ];
    expect(
      ScheduleValidator.diaPermitido(
        DateTime(2026, 12, 13),
        domiciliar: false,
        janelasPonto: janelas,
      ),
      isTrue,
    );
    expect(
      ScheduleValidator.validarJanela(
        data: DateTime(2026, 12, 13),
        inicio: const TimeOfDay(hour: 13, minute: 0),
        fim: const TimeOfDay(hour: 15, minute: 0),
        domiciliar: false,
        janelasPonto: janelas,
      ),
      isNull,
    );
    expect(
      ScheduleValidator.validarJanela(
        data: DateTime(2026, 12, 13),
        inicio: const TimeOfDay(hour: 10, minute: 0),
        fim: const TimeOfDay(hour: 12, minute: 0),
        domiciliar: false,
        janelasPonto: janelas,
      ),
      contains('fora do funcionamento'),
    );
  });
}
