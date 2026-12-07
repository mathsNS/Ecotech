import 'package:dio/dio.dart';

/// Estados brasileiros (sigla e nome completo).
const List<(String sigla, String nome)> estadosBrasil = [
  ('AC', 'Acre'),
  ('AL', 'Alagoas'),
  ('AP', 'Amapá'),
  ('AM', 'Amazonas'),
  ('BA', 'Bahia'),
  ('CE', 'Ceará'),
  ('DF', 'Distrito Federal'),
  ('ES', 'Espírito Santo'),
  ('GO', 'Goiás'),
  ('MA', 'Maranhão'),
  ('MT', 'Mato Grosso'),
  ('MS', 'Mato Grosso do Sul'),
  ('MG', 'Minas Gerais'),
  ('PA', 'Pará'),
  ('PB', 'Paraíba'),
  ('PR', 'Paraná'),
  ('PE', 'Pernambuco'),
  ('PI', 'Piauí'),
  ('RJ', 'Rio de Janeiro'),
  ('RN', 'Rio Grande do Norte'),
  ('RS', 'Rio Grande do Sul'),
  ('RO', 'Rondônia'),
  ('RR', 'Roraima'),
  ('SC', 'Santa Catarina'),
  ('SP', 'São Paulo'),
  ('SE', 'Sergipe'),
  ('TO', 'Tocantins'),
];

/// Fallback offline com capitais e polos regionais por UF.
const Map<String, List<String>> _cidadesFallbackPorUf = {
  'AC': ['Rio Branco', 'Cruzeiro do Sul'],
  'AL': ['Maceió', 'Arapiraca'],
  'AP': ['Macapá', 'Santana'],
  'AM': ['Manaus', 'Parintins'],
  'BA': ['Salvador', 'Feira de Santana', 'Vitória da Conquista', 'Juazeiro'],
  'CE': [
    'Barbalha',
    'Brejo Santo',
    'Caucaia',
    'Crato',
    'Fortaleza',
    'Iguatu',
    'Juazeiro do Norte',
    'Maracanaú',
    'Missão Velha',
    'Quixadá',
    'Sobral',
  ],
  'DF': ['Brasília'],
  'ES': ['Vitória', 'Vila Velha', 'Serra'],
  'GO': ['Goiânia', 'Anápolis', 'Aparecida de Goiânia'],
  'MA': ['São Luís', 'Imperatriz'],
  'MT': ['Cuiabá', 'Várzea Grande', 'Rondonópolis'],
  'MS': ['Campo Grande', 'Dourados'],
  'MG': ['Belo Horizonte', 'Uberlândia', 'Contagem', 'Juiz de Fora'],
  'PA': ['Belém', 'Ananindeua', 'Santarém'],
  'PB': ['João Pessoa', 'Campina Grande', 'Patos', 'Cajazeiras'],
  'PR': ['Curitiba', 'Londrina', 'Maringá'],
  'PE': ['Recife', 'Caruaru', 'Petrolina', 'Olinda', 'Salgueiro'],
  'PI': ['Teresina', 'Parnaíba', 'Picos'],
  'RJ': ['Rio de Janeiro', 'Niterói', 'Duque de Caxias'],
  'RN': ['Natal', 'Mossoró', 'Parnamirim'],
  'RS': ['Porto Alegre', 'Caxias do Sul', 'Pelotas'],
  'RO': ['Porto Velho', 'Ji-Paraná'],
  'RR': ['Boa Vista'],
  'SC': ['Florianópolis', 'Joinville', 'Blumenau'],
  'SP': ['São Paulo', 'Campinas', 'Santos', 'Ribeirão Preto', 'Sorocaba'],
  'SE': ['Aracaju', 'Nossa Senhora do Socorro'],
  'TO': ['Palmas', 'Araguaína'],
};

/// Consulta municípios por UF na API pública do IBGE com cache e fallback local.
class BrLocationsService {
  BrLocationsService._();

  static final Map<String, List<String>> _cache = {};

  static Future<List<String>> listarCidades(String uf) async {
    final sigla = uf.trim().toUpperCase();
    if (sigla.length != 2) return const [];
    final emCache = _cache[sigla];
    if (emCache != null) return emCache;

    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
        ),
      );
      final resp = await dio.get<List<dynamic>>(
        'https://servicodados.ibge.gov.br/api/v1/localidades/estados/$sigla/municipios?orderBy=nome',
      );
      final lista = (resp.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((item) => '${item['nome'] ?? ''}'.trim())
          .where((nome) => nome.isNotEmpty)
          .toList();
      if (lista.isNotEmpty) {
        _cache[sigla] = lista;
        return lista;
      }
    } catch (_) {
      // Fallback local quando offline ou em ambiente isolado de teste.
    }

    return _cidadesFallbackPorUf[sigla] ?? const [];
  }
}
