import 'package:engine/engine.dart';
import 'package:postgres/postgres.dart';

/// Converte dados do banco em modelos do motor.
class Repositorio {
  /// Carrega um clube e seu elenco como [Clube] do motor.
  /// Os ids dos atletas no motor são os ids do banco, em texto.
  static Future<Clube> carregarClube(Session s, int clubeId) async {
    final c = await s.execute(
      Sql.named('SELECT nome FROM clube WHERE id = @c'),
      parameters: {'c': clubeId},
    );
    if (c.isEmpty) throw StateError('Clube $clubeId não existe');
    final a = await s.execute(
      Sql.named('SELECT id, nome, idade, posicao, secundarias, atributos '
          'FROM atleta WHERE clube_id = @c ORDER BY id'),
      parameters: {'c': clubeId},
    );
    return Clube(
      id: '$clubeId',
      nome: c.first[0] as String,
      elenco: [for (final x in a) atletaDaLinha(x)],
    );
  }

  static Atleta atletaDaLinha(ResultRow x) => Atleta(
        id: '${x[0]}',
        nome: x[1] as String,
        idade: x[2] as int,
        posicao: Posicao.values.byName(x[3] as String),
        secundarias: (x[4] as List)
            .map((s) => Posicao.values.byName(s as String))
            .toList(),
        atributos: Atributos.fromJson(Map<String, dynamic>.from(x[5] as Map)),
      );
}
