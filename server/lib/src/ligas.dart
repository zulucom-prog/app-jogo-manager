import 'dart:convert';
import 'dart:math';

import 'package:engine/engine.dart';
import 'package:postgres/postgres.dart';

import 'http_util.dart';
import 'repositorio.dart';
import 'seguranca.dart';
import 'taticas.dart';

/// Criação de ligas privadas, convites e escolha de clubes.
class Ligas {
  Ligas(this._banco, {required this.urlApp}) : _taticas = Taticas(_banco);

  final Pool<void> _banco;
  final Taticas _taticas;

  /// Endereço do app usado para montar o link de convite.
  final String urlApp;

  static const minimoClubes = 4;
  static const maximoClubes = 20;

  /// Tempo real de uma partida ao vivo quando a liga não informa outro.
  static const duracaoPartidaPadrao = 5;

  static final _horario = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

  String linkConvite(String codigo) => '$urlApp/#/convite/$codigo';

  /// Cria a liga, gera os clubes fictícios e seus elencos.
  Future<Map<String, dynamic>> criar(
      int usuarioId, Map<String, dynamic> d) async {
    final nome = campo<String>(d, 'nome').trim();
    final quantidade = campo<int>(d, 'quantidadeClubes');
    final completarComIa = campoOpcional<bool>(d, 'completarComIa') ?? true;
    final saldoInicial = campoOpcional<int>(d, 'saldoInicial') ?? 20000000;
    final dias = (campoOpcional<List<dynamic>>(d, 'diasDaSemana') ?? [3, 7])
        .map((x) => x is int ? x : throw ErroApi(400, 'Dia inválido'))
        .toList();
    final horario = campoOpcional<String>(d, 'horario') ?? '21:00';
    final duracao =
        campoOpcional<int>(d, 'duracaoPartidaMinutos') ?? duracaoPartidaPadrao;

    if (nome.length < 3 || nome.length > 50) {
      throw ErroApi(400, 'O nome da liga precisa ter entre 3 e 50 caracteres');
    }
    if (quantidade < minimoClubes || quantidade > maximoClubes) {
      throw ErroApi(
          400, 'A liga precisa ter entre $minimoClubes e $maximoClubes clubes');
    }
    if (saldoInicial < 0 || saldoInicial > 1000000000) {
      throw ErroApi(400, 'Saldo inicial fora do limite');
    }
    if (dias.isEmpty || dias.any((x) => x < 1 || x > 7)) {
      throw ErroApi(
          400, 'Dias da semana devem ir de 1 (segunda) a 7 (domingo)');
    }
    if (!_horario.hasMatch(horario)) {
      throw ErroApi(400, 'Horário deve estar no formato HH:MM');
    }
    if (duracao < 1 || duracao > 60) {
      throw ErroApi(400, 'A partida deve durar de 1 a 60 minutos');
    }

    final configuracao = {
      'quantidadeClubes': quantidade,
      'completarComIa': completarComIa,
      'saldoInicial': saldoInicial,
      'diasDaSemana': (dias.toSet().toList()..sort()),
      'horario': horario,
      'duracaoPartidaMinutos': duracao,
      'fusoHorario': 'America/Sao_Paulo',
    };
    final semente = Random.secure().nextInt(1 << 31);
    final clubes = Gerador(semente).liga(quantidade);

    return _banco.runTx((tx) async {
      final codigo = await _codigoLivre(tx);
      final u = await tx.execute(
        Sql.named('INSERT INTO universo '
            '(nome, organizador_id, codigo_convite, configuracao, semente) '
            'VALUES (@nome, @org, @codigo, @config::jsonb, @semente) '
            'RETURNING id'),
        parameters: {
          'nome': nome,
          'org': usuarioId,
          'codigo': codigo,
          'config': jsonEncode(configuracao),
          'semente': semente,
        },
      );
      final universoId = u.first[0] as int;
      for (final c in clubes) {
        final nivel = c.elenco.map((a) => a.geral).reduce((a, b) => a + b) /
            c.elenco.length;
        final r = await tx.execute(
          Sql.named('INSERT INTO clube (universo_id, nome, nivel, saldo) '
              'VALUES (@u, @nome, @nivel, @saldo) RETURNING id'),
          parameters: {
            'u': universoId,
            'nome': c.nome,
            'nivel': nivel.toStringAsFixed(2),
            'saldo': saldoInicial,
          },
        );
        final clubeId = r.first[0] as int;
        for (final a in c.elenco) {
          await tx.execute(
            Sql.named('INSERT INTO atleta (universo_id, clube_id, nome, idade, '
                'posicao, secundarias, atributos) VALUES (@u, @c, @nome, '
                '@idade, @pos, @sec, @attr::jsonb)'),
            parameters: {
              'u': universoId,
              'c': clubeId,
              'nome': a.nome,
              'idade': a.idade,
              'pos': a.posicao.name,
              'sec': TypedValue(
                  Type.textArray, a.secundarias.map((p) => p.name).toList()),
              'attr': jsonEncode(a.atributos.toJson()),
            },
          );
        }
      }
      // Todos os clubes começam com a IA; ela já deixa uma tática salva.
      await _taticas.escalarClubesDaIa(tx, universoId);
      await _auditar(tx, universoId, usuarioId, 'criar_liga', configuracao);
      return {
        'id': universoId,
        'nome': nome,
        'codigoConvite': codigo,
        'linkConvite': linkConvite(codigo),
        'configuracao': configuracao,
      };
    });
  }

  Future<String> _codigoLivre(TxSession tx) async {
    for (var i = 0; i < 20; i++) {
      final codigo = Seguranca.gerarCodigoConvite();
      final r = await tx.execute(
          Sql.named('SELECT 1 FROM universo WHERE codigo_convite = @c'),
          parameters: {'c': codigo});
      if (r.isEmpty) return codigo;
    }
    throw StateError('Não foi possível gerar um código de convite livre');
  }

  /// Prévia da liga a partir do código: nome e clubes livres.
  Future<Map<String, dynamic>> previaConvite(String codigo) async {
    final u = await _universoPorCodigo(_banco, codigo);
    return {
      'id': u['id'],
      'nome': u['nome'],
      'organizador': u['organizador'],
      'estado': u['estado'],
      'clubes': await _clubes(_banco, u['id'] as int),
    };
  }

  /// Usuário assume um clube livre da liga do código.
  Future<Map<String, dynamic>> entrar(
      int usuarioId, String codigo, Map<String, dynamic> d) async {
    final clubeId = campo<int>(d, 'clubeId');
    return _banco.runTx((tx) async {
      final u = await _universoPorCodigo(tx, codigo);
      final universoId = u['id'] as int;
      if (u['estado'] == 'encerrada') {
        throw ErroApi(409, 'Esta liga já terminou');
      }
      // Trava o clube para que dois participantes não o escolham juntos.
      final c = await tx.execute(
        Sql.named('SELECT controlador FROM clube '
            'WHERE id = @c AND universo_id = @u FOR UPDATE'),
        parameters: {'c': clubeId, 'u': universoId},
      );
      if (c.isEmpty) throw ErroApi(404, 'Clube não encontrado nesta liga');
      if (c.first[0] == 'humano') {
        throw ErroApi(409, 'Este clube já tem um gestor');
      }
      // Com a liga em andamento, só entra quem assume um clube deixado por
      // outro gestor (abandono). Os clubes da IA desde o início seguem com ela.
      if (u['estado'] != 'aguardando' && !await _foiAbandonado(tx, clubeId)) {
        throw ErroApi(409,
            'Esta liga já começou. Só é possível assumir um clube que o gestor deixou');
      }
      final ja = await tx.execute(
        Sql.named('SELECT 1 FROM participacao '
            "WHERE universo_id = @u AND usuario_id = @us AND estado <> 'abandonou'"),
        parameters: {'u': universoId, 'us': usuarioId},
      );
      if (ja.isNotEmpty) throw ErroApi(409, 'Você já participa desta liga');
      await tx.execute(
        Sql.named(
            'INSERT INTO participacao (universo_id, usuario_id, clube_id) '
            'VALUES (@u, @us, @c)'),
        parameters: {'u': universoId, 'us': usuarioId, 'c': clubeId},
      );
      await tx.execute(
        Sql.named("UPDATE clube SET controlador = 'humano' WHERE id = @c"),
        parameters: {'c': clubeId},
      );
      await _auditar(
          tx, universoId, usuarioId, 'assumir_clube', {'clubeId': clubeId});
      return {'ligaId': universoId, 'clubeId': clubeId};
    });
  }

  /// O gestor deixa o clube (abandono). O clube volta para a IA, com elenco,
  /// saldo e tática como estão, e fica livre para outra pessoa assumir pelo
  /// convite, mesmo com a liga em andamento. A pessoa deixa de ver a liga,
  /// salvo se for a organizadora.
  Future<Map<String, dynamic>> sair(int usuarioId, int ligaId) {
    return _banco.runTx((tx) async {
      final r = await tx.execute(
        Sql.named('SELECT id, clube_id FROM participacao '
            'WHERE universo_id = @u AND usuario_id = @us '
            "AND estado <> 'abandonou' FOR UPDATE"),
        parameters: {'u': ligaId, 'us': usuarioId},
      );
      if (r.isEmpty) throw ErroApi(404, 'Você não tem clube nesta liga');
      final clubeId = r.first[1] as int;
      await tx.execute(
        Sql.named("UPDATE participacao SET estado = 'abandonou', "
            'saiu_em = now(), aviso = NULL WHERE id = @id'),
        parameters: {'id': r.first[0]},
      );
      await tx.execute(
        Sql.named("UPDATE clube SET controlador = 'ia' WHERE id = @c"),
        parameters: {'c': clubeId},
      );
      await _auditar(
          tx, ligaId, usuarioId, 'deixar_clube', {'clubeId': clubeId});
      return {'ligaId': ligaId, 'clubeId': clubeId};
    });
  }

  Future<bool> _foiAbandonado(Session s, int clubeId) async => (await s.execute(
        Sql.named('SELECT 1 FROM participacao '
            "WHERE clube_id = @c AND estado = 'abandonou' LIMIT 1"),
        parameters: {'c': clubeId},
      ))
          .isNotEmpty;

  /// Ligas do usuário, com o clube que ele administra.
  Future<List<Map<String, dynamic>>> minhas(int usuarioId) async {
    final r = await _banco.execute(
      Sql.named('''
        SELECT u.id, u.nome, u.estado, c.id AS clube_id, c.nome AS clube_nome,
               (u.organizador_id = @us) AS organizador
        FROM participacao p
        JOIN universo u ON u.id = p.universo_id
        JOIN clube c ON c.id = p.clube_id
        WHERE p.usuario_id = @us AND p.estado <> 'abandonou'
        UNION ALL
        SELECT u.id, u.nome, u.estado, NULL, NULL, TRUE
        FROM universo u
        WHERE u.organizador_id = @us AND NOT EXISTS (
          SELECT 1 FROM participacao p
          WHERE p.universo_id = u.id AND p.usuario_id = @us
            AND p.estado <> 'abandonou')
        ORDER BY 1 DESC
      '''),
      parameters: {'us': usuarioId},
    );
    return [
      for (final l in r)
        {
          'id': l[0],
          'nome': l[1],
          'estado': l[2],
          'clubeId': l[3],
          'clubeNome': l[4],
          'organizador': l[5],
        }
    ];
  }

  /// Detalhes da liga. Só para participantes e organizador.
  Future<Map<String, dynamic>> detalhes(int usuarioId, int ligaId) async {
    await exigirMembro(usuarioId, ligaId);
    final r = await _banco.execute(
      Sql.named('''
        SELECT u.id, u.nome, u.estado, u.codigo_convite, u.configuracao,
               o.nome AS organizador, (u.organizador_id = @us) AS sou_organizador
        FROM universo u JOIN usuario o ON o.id = u.organizador_id
        WHERE u.id = @id
      '''),
      parameters: {'id': ligaId, 'us': usuarioId},
    );
    final l = r.first.toColumnMap();
    final meu = await _banco.execute(
      Sql.named('SELECT clube_id, estado, aviso FROM participacao '
          'WHERE universo_id = @u '
          "AND usuario_id = @us AND estado <> 'abandonou'"),
      parameters: {'u': ligaId, 'us': usuarioId},
    );
    final temporada = await _banco.execute(
      Sql.named('SELECT max(numero) FROM temporada WHERE universo_id = @u'),
      parameters: {'u': ligaId},
    );
    return {
      'id': l['id'],
      'nome': l['nome'],
      'estado': l['estado'],
      'organizador': l['organizador'],
      'souOrganizador': l['sou_organizador'],
      'codigoConvite': l['codigo_convite'],
      'linkConvite': linkConvite(l['codigo_convite'] as String),
      'configuracao': l['configuracao'],
      'meuClubeId': meu.isEmpty ? null : meu.first[0],
      'meuEstado': meu.isEmpty ? null : meu.first[1],
      'aviso': meu.isEmpty ? null : meu.first[2],
      'temporadaAtual': temporada.first[0],
      'clubes': await _clubes(_banco, ligaId),
    };
  }

  /// Apaga o aviso mostrado ao gestor que voltou depois de ausente.
  Future<void> dispensarAviso(int usuarioId, int ligaId) => _banco.execute(
        Sql.named('UPDATE participacao SET aviso = NULL '
            'WHERE universo_id = @u AND usuario_id = @us '
            "AND estado <> 'abandonou'"),
        parameters: {'u': ligaId, 'us': usuarioId},
      );

  /// Elenco de um clube. Só para participantes da liga do clube.
  Future<Map<String, dynamic>> elenco(int usuarioId, int clubeId) async {
    final c = await _banco.execute(
      Sql.named(
          'SELECT universo_id, nome, nivel, saldo FROM clube WHERE id = @c'),
      parameters: {'c': clubeId},
    );
    if (c.isEmpty) throw ErroApi(404, 'Clube não encontrado');
    await exigirMembro(usuarioId, c.first[0] as int);
    final a = await _banco.execute(
      Sql.named('SELECT id, nome, idade, posicao, secundarias, atributos '
          'FROM atleta WHERE clube_id = @c ORDER BY id'),
      parameters: {'c': clubeId},
    );
    return {
      'id': clubeId,
      'nome': c.first[1],
      'nivel': double.parse(c.first[2].toString()),
      'saldo': c.first[3],
      'atletas': [
        for (final x in a)
          () {
            final atleta = Repositorio.atletaDaLinha(x);
            return {...atleta.toJson(), 'geral': atleta.geral};
          }(),
      ],
    };
  }

  Future<void> exigirMembro(int usuarioId, int ligaId) async {
    final r = await _banco.execute(
      Sql.named('''
        SELECT 1 FROM universo WHERE id = @l AND organizador_id = @us
        UNION ALL
        SELECT 1 FROM participacao WHERE universo_id = @l AND usuario_id = @us
          AND estado <> 'abandonou'
      '''),
      parameters: {'l': ligaId, 'us': usuarioId},
    );
    if (r.isEmpty) throw ErroApi(404, 'Liga não encontrada');
  }

  Future<Map<String, dynamic>> _universoPorCodigo(
      Session s, String codigo) async {
    final r = await s.execute(
      Sql.named('SELECT u.id, u.nome, u.estado, o.nome FROM universo u '
          'JOIN usuario o ON o.id = u.organizador_id '
          'WHERE u.codigo_convite = @c'),
      parameters: {'c': codigo.trim().toUpperCase()},
    );
    if (r.isEmpty) throw ErroApi(404, 'Código de convite não encontrado');
    return {
      'id': r.first[0],
      'nome': r.first[1],
      'estado': r.first[2],
      'organizador': r.first[3],
    };
  }

  Future<List<Map<String, dynamic>>> _clubes(Session s, int universoId) async {
    final r = await s.execute(
      Sql.named('''
        SELECT c.id, c.nome, c.nivel, c.controlador, us.nome,
               p.estado = 'ausente',
               c.controlador = 'ia' AND (u.estado = 'aguardando' OR EXISTS (
                 SELECT 1 FROM participacao x
                 WHERE x.clube_id = c.id AND x.estado = 'abandonou'))
        FROM clube c
        JOIN universo u ON u.id = c.universo_id
        LEFT JOIN participacao p ON p.clube_id = c.id AND p.estado <> 'abandonou'
        LEFT JOIN usuario us ON us.id = p.usuario_id
        WHERE c.universo_id = @u
        ORDER BY c.nivel DESC, c.id
      '''),
      parameters: {'u': universoId},
    );
    return [
      for (final c in r)
        {
          'id': c[0],
          'nome': c[1],
          'nivel': double.parse(c[2].toString()),
          'controlador': c[3],
          'gestor': c[4],
          'gestorAusente': c[5] == true,
          // Pode ser escolhido pelo convite: antes do início, qualquer clube
          // da IA; depois, só os que um gestor deixou.
          'livre': c[6] == true,
        }
    ];
  }

  Future<void> _auditar(TxSession tx, int universoId, int usuarioId,
      String acao, Map<String, dynamic> dados) {
    return tx.execute(
      Sql.named('INSERT INTO auditoria (universo_id, usuario_id, acao, dados) '
          'VALUES (@u, @us, @a, @d::jsonb)'),
      parameters: {
        'u': universoId,
        'us': usuarioId,
        'a': acao,
        'd': jsonEncode(dados),
      },
    );
  }
}
