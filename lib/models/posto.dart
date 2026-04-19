class Posto {
  final int id;
  final String nome;
  final double lat;
  final double lng;
  final String endereco;
  final String descricao;
  final String link;

  Posto({
    required this.id,
    required this.nome,
    required this.lat,
    required this.lng,
    required this.endereco,
    required this.descricao,
    required this.link,
  });

  factory Posto.fromJson(Map<String, dynamic> json) {
    return Posto(
      id: json['id'],
      nome: json['nome'],
      lat: json['lat'],
      lng: json['lng'],
      endereco: json['endereco'],
      descricao: json['descricao'],
      link: json['link'],
    );
  }
}