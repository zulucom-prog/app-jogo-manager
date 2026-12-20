import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';

import 'http_util.dart';
import 'inatividade.dart';
import 'seguranca.dart';

/// Cadastro, login e autenticação por token.
class Contas {
  Contas(this._banco, this._seguranca) : _inatividade = Inatividade(_banco);

  final Pool<void> _banco;
  final Inatividade _inatividade;
  final Seguranca _seguranca;
  static const validadeSessao = Duration(days: 30);
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  Future<Map<String, dynamic>> cadastrar(Map<String, dynamic> d) async {
    final email = campo<String>(d, 'email').trim().toLowerCase();
    final senha = campo<String>(d, 'senha');
    final nome = campo<String>(d, 'nome').trim();
    if (!_email.hasMatch(email)) throw ErroApi(400, 'E-mail inválido');
    if (senha.length < 8) {
      throw ErroApi(400, 'A senha precisa ter pelo menos 8 caracteres');
    }
    if (nome.length < 2 || nome.length > 40) {
      throw ErroApi(400, 'O nome precisa ter entre 2 e 40 caracteres');
    }
    final hash = _seguranca.gerarHashSenha(senha);
    try {
      final r = await _banco.execute(
        Sql.named('INSERT INTO usuario (email, nome, senha_hash) '
            'VALUES (@email, @nome, @hash) RETURNING id'),
        parameters: {'email': email, 'nome': nome, 'hash': hash},
      );
      final id = r.first[0] as int;
      return {
        'token': await _criarSessao(id),
        'usuario': {'id': id, 'email': email, 'nome': nome},
      };
    } on ServerException catch (e) {
      if (e.code == '23505') {
        throw ErroApi(409, 'Já existe uma conta com este e-mail');
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> entrar(Map<String, dynamic> d) async {
    final email = campo<String>(d, 'email').trim().toLowerCase();
    final senha = campo<String>(d, 'senha');
    final r = await _banco.execute(
      Sql.named(
          'SELECT id, nome, senha_hash FROM usuario WHERE email = @email'),
      parameters: {'email': email},
    );
    if (r.isEmpty || !_seguranca.conferirSenha(senha, r.first[2] as String)) {
      throw ErroApi(401, 'E-mail ou senha incorretos');
    }
    final id = r.first[0] as int;
    return {
      'token': await _criarSessao(id),
      'usuario': {'id': id, 'email': email, 'nome': r.first[1]},
    };
  }

  Future<Map<String, dynamic>> usuario(int id) async {
    final r = await _banco.execute(
      Sql.named('SELECT id, email, nome FROM usuario WHERE id = @id'),
      parameters: {'id': id},
    );
    return r.first.toColumnMap();
  }

  Future<String> _criarSessao(int usuarioId) async {
    final token = Seguranca.gerarToken();
    await _banco.execute(
      Sql.named('INSERT INTO sessao (token_hash, usuario_id, expira_em) '
          'VALUES (@h, @u, @exp)'),
      parameters: {
        'h': Seguranca.hashToken(token),
        'u': usuarioId,
        'exp': DateTime.now().toUtc().add(validadeSessao),
      },
    );
    return token;
  }

  /// Devolve o id do usuário do token `Authorization: Bearer ...`, ou 401.
  Future<int> autenticar(Request req) async {
    final cab = req.headers['authorization'] ?? '';
    if (!cab.startsWith('Bearer ')) {
      throw ErroApi(401, 'Faça login para continuar');
    }
    return autenticarToken(cab.substring(7).trim());
  }

  /// Marca que o usuário está usando o app (por exemplo, assistindo a uma
  /// partida pelo WebSocket).
  Future<void> registrarAtividade(int usuarioId) =>
      _inatividade.registrarAtividade(usuarioId);

  /// Valida um token de sessão (usado também pelo WebSocket, que no
  /// navegador não consegue mandar o cabeçalho `Authorization`).
  Future<int> autenticarToken(String token) async {
    if (token.isEmpty) throw ErroApi(401, 'Faça login para continuar');
    final r = await _banco.execute(
      Sql.named('SELECT usuario_id FROM sessao '
          'WHERE token_hash = @h AND expira_em > now()'),
      parameters: {'h': Seguranca.hashToken(token)},
    );
    if (r.isEmpty) throw ErroApi(401, 'Sessão expirada. Faça login de novo');
    final usuarioId = r.first[0] as int;
    await _inatividade.registrarAtividade(usuarioId);
    return usuarioId;
  }
}
