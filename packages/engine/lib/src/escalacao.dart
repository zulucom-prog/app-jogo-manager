import 'modelos.dart';

/// Escala automaticamente os melhores 11 de um elenco para uma formação.
///
/// Usado pela IA e como sugestão para o gestor humano. Preenche primeiro o
/// goleiro e depois cada vaga com o melhor atleta ainda livre, considerando
/// a nota na posição e a adequação. Atletas em [indisponiveis] (lesionados,
/// suspensos) são ignorados.
Tatica escalarAutomaticamente(
  Clube clube,
  Formacao formacao, {
  Estilo estilo = Estilo.equilibrado,
  double pressao = 0.5,
  Set<String> indisponiveis = const {},
}) {
  final livres =
      clube.elenco.where((a) => !indisponiveis.contains(a.id)).toList();
  if (livres.length < 11) {
    throw StateError('${clube.nome} tem menos de 11 atletas disponíveis');
  }
  final titulares = List<String?>.filled(11, null);

  // Ordem de preenchimento: goleiro, depois vagas mais específicas.
  final ordem = List.generate(11, (i) => i)
    ..sort((a, b) {
      int peso(Posicao p) => p == Posicao.goleiro ? 0 : 1;
      return peso(formacao.posicoes[a]).compareTo(peso(formacao.posicoes[b]));
    });

  for (final i in ordem) {
    final pos = formacao.posicoes[i];
    Atleta? melhor;
    var melhorNota = -1.0;
    for (final a in livres) {
      final nota = a.notaNaPosicao(pos) * a.adequacao(pos);
      if (nota > melhorNota) {
        melhorNota = nota;
        melhor = a;
      }
    }
    titulares[i] = melhor!.id;
    livres.remove(melhor);
  }

  return Tatica(
    formacao: formacao,
    titulares: titulares.cast<String>(),
    estilo: estilo,
    pressao: pressao,
  );
}
