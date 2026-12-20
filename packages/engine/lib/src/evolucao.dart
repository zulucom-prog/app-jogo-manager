import 'aleatorio.dart';
import 'modelos.dart';

/// Um ano a mais na vida do atleta, aplicado na virada de temporada.
///
/// Cada atributo muda de acordo com a idade: jovens melhoram (sem passar do
/// potencial), quem está no auge oscila pouco e os mais velhos caem. O
/// gerador [r] deve ser derivado da semente do universo, da temporada e do
/// atleta, para a virada poder ser refeita igual.
Atleta evoluir(Atleta a, Aleatorio r) {
  final (minimo, maximo) = switch (a.idade) {
    <= 21 => (1, 3),
    <= 24 => (0, 2),
    <= 29 => (-1, 1),
    <= 32 => (-2, 0),
    _ => (-3, -1),
  };
  final teto = a.atributos.potencial;
  int mudar(int valor) {
    final delta = minimo + r.proximoInt(maximo - minimo + 1);
    var novo = valor + delta;
    if (delta > 0 && novo > teto) novo = valor > teto ? valor : teto;
    return novo.clamp(1, 99);
  }

  final x = a.atributos;
  return Atleta(
    id: a.id,
    nome: a.nome,
    idade: a.idade + 1,
    posicao: a.posicao,
    secundarias: a.secundarias,
    atributos: Atributos(
      finalizacao: mudar(x.finalizacao),
      passe: mudar(x.passe),
      drible: mudar(x.drible),
      desarme: mudar(x.desarme),
      marcacao: mudar(x.marcacao),
      velocidade: mudar(x.velocidade),
      fisico: mudar(x.fisico),
      goleiro: mudar(x.goleiro),
      potencial: x.potencial,
    ),
  );
}
