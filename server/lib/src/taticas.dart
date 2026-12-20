import 'dart:convert';

import 'package:engine/engine.dart';
import 'package:postgres/postgres.dart';

import 'http_util.dart';
import 'repositorio.dart';

/// Táticas dos clubes: salvar, consultar a vigente e sugerir escalação.
class Taticas {
  Taticas(this._banco);

  final Pool<void> _banco;

  /// Garante que o usuário é o gestor humano do clube.
  Future<void> exigirGestor(int usuarioId, int clubeId) async {
    final r = await _banco.execute(
      Sql.named('SELECT 1 FROM participacao WHERE usuario_id = @u '
          "AND clube_id = @c AND estado <> 'abandonou'"),
      parameters: {'u': usuarioId, 'c': clubeId},
    );
    if (r.isEmpty) {
      throw ErroApi(403, 'Só o gestor do clube pode ver e mudar a tática');
    }
  }

  /// Tática vigente: a última salva, ou uma sugestão automática se o clube
  /// nunca salvou nenhuma.
  Future<Map<String, dynamic>> vigente(Session s, int clubeId) async {
    final r = await s.execute(
      Sql.named('SELECT dados, autor, salva_em FROM tatica '
          'WHERE clube_id = @c ORDER BY id DESC LIMIT 1'),
      parameters: {'c': clubeId},
    );
    if (r.isNotEmpty) {
      return {
        ...Map<String, dynamic>.from(r.first[0] as Map),
        'autor': r.first[1],
        'salvaEm': (r.first[2] as DateTime).toUtc().toIso8601String(),
        'sugerida': false,
      };
    }
    final clube = await Repositorio.carregarClube(s, clubeId);
    return {
      ...escalarAutomaticamente(clube, Formacao.f442).toJson(),
      'autor': 'ia',
      'salvaEm': null,
      'sugerida': true,
    };
  }

  Future<Map<String, dynamic>> consultar(int usuarioId, int clubeId) async {
    await exigirGestor(usuarioId, clubeId);
    return vigente(_banco, clubeId);
  }

  /// Valida e salva a tática enviada pelo gestor.
  Future<Map<String, dynamic>> salvar(
      int usuarioId, int clubeId, Map<String, dynamic> d) async {
    await exigirGestor(usuarioId, clubeId);
    final clube = await Repositorio.carregarClube(_banco, clubeId);
    final tatica = _validar(clube, d);
    await _gravar(_banco, clubeId, tatica, 'humano', usuarioId);
    return vigente(_banco, clubeId);
  }

  /// Sugere a melhor escalação para a formação pedida (não salva).
  Future<Map<String, dynamic>> sugerir(
      int usuarioId, int clubeId, Map<String, dynamic> d) async {
    await exigirGestor(usuarioId, clubeId);
    final clube = await Repositorio.carregarClube(_banco, clubeId);
    final formacao = _formacao(campoOpcional<String>(d, 'formacao') ?? 'f442');
    return escalarAutomaticamente(clube, formacao).toJson();
  }

  /// A IA escala todos os clubes sem gestor humano de uma liga.
  /// Retorna quantos clubes foram escalados.
  Future<int> escalarClubesDaIa(Session s, int universoId) async {
    final r = await s.execute(
      Sql.named("SELECT id FROM clube WHERE universo_id = @u "
          "AND controlador = 'ia' ORDER BY id"),
      parameters: {'u': universoId},
    );
    for (final linha in r) {
      final clubeId = linha[0] as int;
      final clube = await Repositorio.carregarClube(s, clubeId);
      // Clubes da IA variam a formação de forma estável pelo id.
      final formacao = Formacao.values[clubeId % Formacao.values.length];
      await _gravar(
          s, clubeId, escalarAutomaticamente(clube, formacao), 'ia', null);
    }
    return r.length;
  }

  Formacao _formacao(String nome) {
    try {
      return Formacao.values.byName(nome);
    } on ArgumentError {
      throw ErroApi(400, 'Formação desconhecida: $nome');
    }
  }

  Tatica _validar(Clube clube, Map<String, dynamic> d) {
    final formacao = _formacao(campo<String>(d, 'formacao'));
    final titulares = campo<List<dynamic>>(d, 'titulares')
        .map((x) => x is String
            ? x
            : (x is int ? '$x' : throw ErroApi(400, 'Titular inválido')))
        .toList();
    final estiloNome = campoOpcional<String>(d, 'estilo') ?? 'equilibrado';
    final pressao = (campoOpcional<num>(d, 'pressao') ?? 0.5).toDouble();
    final Estilo estilo;
    try {
      estilo = Estilo.values.byName(estiloNome);
    } on ArgumentError {
      throw ErroApi(400, 'Estilo desconhecido: $estiloNome');
    }
    final ids = clube.elenco.map((a) => a.id).toSet();
    final estranhos = titulares.where((t) => !ids.contains(t));
    if (estranhos.isNotEmpty) {
      throw ErroApi(400, 'Atleta fora do elenco: ${estranhos.first}');
    }
    try {
      return Tatica(
        formacao: formacao,
        titulares: titulares,
        estilo: estilo,
        pressao: pressao,
      );
    } on ArgumentError catch (e) {
      throw ErroApi(400, '${e.message}');
    }
  }

  Future<void> _gravar(
      Session s, int clubeId, Tatica t, String autor, int? usuarioId) {
    return s.execute(
      Sql.named('INSERT INTO tatica (clube_id, dados, autor, usuario_id) '
          'VALUES (@c, @d::jsonb, @a, @u)'),
      parameters: {
        'c': clubeId,
        'd': jsonEncode(t.toJson()),
        'a': autor,
        'u': usuarioId,
      },
    );
  }
}
