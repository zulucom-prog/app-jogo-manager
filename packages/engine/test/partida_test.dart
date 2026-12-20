import 'package:engine/engine.dart';
import 'package:test/test.dart';

/// Monta uma partida entre clubes gerados com os níveis indicados.
SimulacaoPartida montar(int semente,
    {double nivelCasa = 70, double nivelFora = 70, int geradorSemente = 100}) {
  final g = Gerador(geradorSemente);
  final casa = g.clube(nivelCasa);
  final fora = g.clube(nivelFora);
  return SimulacaoPartida(
    mandante: casa,
    taticaMandante: escalarAutomaticamente(casa, Formacao.f442),
    visitante: fora,
    taticaVisitante: escalarAutomaticamente(fora, Formacao.f442),
    semente: semente,
  );
}

List<Map<String, dynamic>> json(List<Evento> e) =>
    e.map((x) => x.toJson()).toList();

void main() {
  group('reprodutibilidade', () {
    test('mesma semente gera exatamente a mesma partida', () {
      final a = montar(7)..simularAteOFim();
      final b = montar(7)..simularAteOFim();
      expect(json(a.eventos), json(b.eventos));
    });

    test('sementes diferentes geram partidas diferentes', () {
      final diferentes = List.generate(20, (s) {
        final x = montar(s)..simularAteOFim();
        return json(x.eventos).toString();
      }).toSet();
      expect(diferentes.length, greaterThan(15));
    });

    test('partida tem início, intervalo aos 45 e fim aos 90', () {
      final p = montar(1)..simularAteOFim();
      expect(p.eventos.first.tipo, TipoEvento.inicio);
      expect(
          p.eventos.where((e) => e.tipo == TipoEvento.intervalo).single.minuto,
          45);
      expect(p.eventos.last.tipo, TipoEvento.fim);
      expect(p.eventos.last.minuto, 90);
      expect(p.terminou, isTrue);
      expect(p.proximoMinuto(), isEmpty);
    });
  });

  group('intervenções', () {
    test('não alteram nada antes do minuto e alteram o que vem depois', () {
      var mudouDepois = 0;
      for (var s = 0; s < 60; s++) {
        final base = montar(s);
        final alterada = montar(s);
        for (var m = 0; m < 60; m++) {
          base.proximoMinuto();
          alterada.proximoMinuto();
        }
        alterada.intervir(Lado.mandante,
            const MudancaTatica(estilo: Estilo.ofensivo, pressao: 1));
        base.simularAteOFim();
        alterada.simularAteOFim();

        final antesBase = base.eventos.where((e) => e.minuto <= 60);
        final antesAlterada = alterada.eventos
            .where((e) => e.minuto <= 60 && e.tipo != TipoEvento.mudancaTatica);
        expect(json(antesAlterada.toList()), json(antesBase.toList()),
            reason: 'semente $s: o passado não pode mudar');

        final depoisBase =
            json(base.eventos.where((e) => e.minuto > 60).toList());
        final depoisAlterada =
            json(alterada.eventos.where((e) => e.minuto > 60).toList());
        if (depoisBase.toString() != depoisAlterada.toString()) mudouDepois++;
      }
      expect(mudouDepois, greaterThan(20),
          reason: 'a intervenção deve mudar o futuro em boa parte dos jogos');
    });

    test('estilo ofensivo gera mais finalizações que o defensivo', () {
      int finalizacoes(Estilo estilo) {
        var total = 0;
        for (var s = 0; s < 300; s++) {
          final p = montar(s);
          p.intervir(Lado.mandante, MudancaTatica(estilo: estilo));
          p.simularAteOFim();
          total += p.estatisticas(Lado.mandante).finalizacoes;
        }
        return total;
      }

      expect(finalizacoes(Estilo.ofensivo),
          greaterThan(finalizacoes(Estilo.defensivo)));
    });

    test('substituição troca o atleta e respeita as regras', () {
      final p = montar(3);
      final g = Gerador(100);
      final casa = g.clube(70);
      final titulares = p.emCampo(Lado.mandante).cast<String>();
      final reservas = casa.elenco
          .map((a) => a.id)
          .where((id) => !titulares.contains(id))
          .toList();

      for (var m = 0; m < 30; m++) {
        p.proximoMinuto();
      }
      p.intervir(
          Lado.mandante, Substituicao(sai: titulares[9], entra: reservas[0]));
      expect(p.emCampo(Lado.mandante)[9], reservas[0]);
      expect(p.eventos.last.tipo, TipoEvento.substituicao);

      // Quem saiu não volta; quem não está em campo não sai.
      expect(
          () => p.intervir(Lado.mandante,
              Substituicao(sai: titulares[8], entra: titulares[9])),
          throwsArgumentError);
      expect(
          () => p.intervir(Lado.mandante,
              Substituicao(sai: reservas[5], entra: reservas[1])),
          throwsArgumentError);
      expect(
          () => p.intervir(
              Lado.mandante, Substituicao(sai: titulares[8], entra: 'ninguem')),
          throwsArgumentError);
      expect(p.estatisticas(Lado.mandante).substituicoes, 1);

      // Limite de 5.
      for (var i = 1; i <= 4; i++) {
        p.intervir(
            Lado.mandante, Substituicao(sai: titulares[i], entra: reservas[i]));
      }
      expect(
          () => p.intervir(Lado.mandante,
              Substituicao(sai: titulares[5], entra: reservas[5])),
          throwsArgumentError);
    });

    test('mudança de formação reorganiza com goleiro no gol', () {
      final p = montar(4);
      final goleiro = p.emCampo(Lado.mandante).first;
      p.intervir(Lado.mandante, const MudancaTatica(formacao: Formacao.f433));
      expect(p.emCampo(Lado.mandante).first, goleiro);
      expect(
          p.emCampo(Lado.mandante).whereType<String>().toSet(), hasLength(11));
    });

    test('não aceita intervenção depois do fim', () {
      final p = montar(5)..simularAteOFim();
      expect(() => p.intervir(Lado.mandante, const MudancaTatica()),
          throwsArgumentError);
    });
  });

  group('regras da partida', () {
    test('segundo amarelo vira vermelho e deixa uma vaga vazia', () {
      for (var s = 0; s < 2000; s++) {
        final p = montar(s)..simularAteOFim();
        final vermelho = p.eventos.where((e) =>
            e.tipo == TipoEvento.cartaoVermelho && e.detalhe != 'direto');
        if (vermelho.isEmpty) continue;
        final e = vermelho.first;
        final amarelos = p.eventos.where((x) =>
            x.tipo == TipoEvento.cartaoAmarelo && x.atletaId == e.atletaId);
        expect(amarelos, hasLength(2));
        expect(p.emCampo(e.lado!), contains(null));
        expect(p.emCampo(e.lado!), isNot(contains(e.atletaId)));
        return;
      }
      fail('nenhuma expulsão em 2000 jogos');
    });

    test('atletas cansam, e pressão alta cansa mais', () {
      double condicaoMedia(double pressao) {
        final p = montar(8);
        p.intervir(Lado.mandante, MudancaTatica(pressao: pressao));
        p.simularAteOFim();
        final ids = p.emCampo(Lado.mandante).whereType<String>();
        return ids
                .map((id) => p.condicao(Lado.mandante, id))
                .reduce((a, b) => a + b) /
            ids.length;
      }

      final leve = condicaoMedia(0);
      final intensa = condicaoMedia(1);
      expect(leve, lessThan(1));
      expect(intensa, lessThan(leve));
    });

    test('placar dos eventos confere com o placar final', () {
      final p = montar(12)..simularAteOFim();
      final gols = p.eventos.where((e) => e.tipo == TipoEvento.gol);
      expect(gols.where((e) => e.lado == Lado.mandante).length, p.golsMandante);
      expect(
          gols.where((e) => e.lado == Lado.visitante).length, p.golsVisitante);
      expect(p.eventos.last.placarMandante, p.golsMandante);
    });
  });

  group('equilíbrio estatístico', () {
    test('time mais forte vence bem mais vezes, mas não sempre', () {
      var forte = 0, fraco = 0;
      const jogos = 1500;
      for (var s = 0; s < jogos; s++) {
        // Alterna o mando para não misturar com a vantagem de casa.
        final forteEmCasa = s.isEven;
        final p = montar(s,
            nivelCasa: forteEmCasa ? 75 : 60,
            nivelFora: forteEmCasa ? 60 : 75,
            geradorSemente: s)
          ..simularAteOFim();
        final golsForte = forteEmCasa ? p.golsMandante : p.golsVisitante;
        final golsFraco = forteEmCasa ? p.golsVisitante : p.golsMandante;
        if (golsForte > golsFraco) forte++;
        if (golsFraco > golsForte) fraco++;
      }
      expect(forte, greaterThan(fraco * 3), reason: 'qualidade predomina');
      expect(fraco, greaterThan(jogos * 0.03), reason: 'zebras existem');
    });

    test('médias ficam em faixas de sanidade (não são metas calibradas)', () {
      final r = calibrar(jogos: 2000, semente: 3);
      expect(r.mediaGols, inInclusiveRange(1.5, 3.5));
      expect(r.pctMandante, greaterThan(r.pctVisitante));
      expect(r.pctEmpate, inInclusiveRange(10, 40));
    });
  });

  test('liga simulada fica perto das médias do Brasileirão 2019-2024', () {
    // Referência (docs/CALIBRACAO.md): 2,39 gols, 46,3% mandante,
    // 27,5% empates, 26,3% visitante. Tolerância larga por usar só 3 temporadas.
    final r = calibrarLiga(temporadas: 3, semente: 5);
    expect(r.mediaGols, inInclusiveRange(2.1, 2.7));
    expect(r.pctMandante, inInclusiveRange(41, 52));
    expect(r.pctEmpate, inInclusiveRange(21, 33));
    expect(r.pctVisitante, inInclusiveRange(21, 32));
  });

  test('eventos viram JSON com placar', () {
    final p = montar(2)..simularAteOFim();
    final j = p.eventos.last.toJson();
    expect(j['tipo'], 'fim');
    expect(j['placar'], [p.golsMandante, p.golsVisitante]);
  });

  group('ao vivo', () {
    test('intervenção vai e volta em JSON', () {
      const s = Substituicao(sai: 'a', entra: 'b');
      final s2 = Intervencao.fromJson(s.toJson()) as Substituicao;
      expect((s2.sai, s2.entra), ('a', 'b'));
      final t = Intervencao.fromJson({
        'tipo': 'tatica',
        'formacao': 'f433',
        'pressao': 0.8,
      }) as MudancaTatica;
      expect(t.formacao, Formacao.f433);
      expect(t.estilo, isNull);
      expect(t.pressao, 0.8);
      for (final ruim in [
        <String, dynamic>{'tipo': 'x'},
        {'tipo': 'substituicao', 'sai': 1, 'entra': 'b'},
        {'tipo': 'tatica'},
        {'tipo': 'tatica', 'formacao': 'f999'},
        {'tipo': 'tatica', 'pressao': 'alta'},
      ]) {
        expect(() => Intervencao.fromJson(ruim), throwsArgumentError,
            reason: '$ruim');
      }
    });

    test('situação mostra campo, reservas e substituições', () {
      final p = montar(4);
      final antes = p.situacao(Lado.mandante);
      expect((antes['emCampo'] as List).length, 11);
      expect((antes['reservas'] as List).length, 11);
      final sai = (antes['emCampo'] as List)[10] as String;
      final entra = (antes['reservas'] as List).first as String;
      p
        ..proximoMinuto()
        ..intervir(Lado.mandante, Substituicao(sai: sai, entra: entra));
      final depois = p.situacao(Lado.mandante);
      expect(depois['substituicoes'], 1);
      expect(depois['emCampo'] as List, contains(entra));
      expect(depois['reservas'] as List, isNot(contains(sai)));
      expect(depois['reservas'] as List, isNot(contains(entra)));
      expect(p.posse, isNotNull);
    });
  });
}
