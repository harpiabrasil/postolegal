import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:url_launcher/url_launcher.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:geolocator/geolocator.dart';

const admins = [
  'josuef1889@gmail.com',
];

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: MapScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  gmaps.GoogleMapController? _mapController;
  gmaps.Marker? _userLocationMarker;

  @override
  void initState() {
    super.initState();
    _verificarPopupDoacao();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _inicializarLocalizacaoAutomatica();
    });
  }

  Future<void> _verificarPopupDoacao() async {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _mostrarPopupDoacao();
    });
  }

  Future<void> _mostrarPopupDoacao() async {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Apoie o projeto'),
          content: const SingleChildScrollView(
            child: Text(
              'Este app é mantido voluntariamente. Considere fazer uma doação para ajudar nos custos de servidor e manutenção.\n\nDeseja contribuir agora?',
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Fechar'),
              onPressed: () => Navigator.of(context).pop(),
            ),
            ElevatedButton(
              child: const Text('Doar'),
              onPressed: () async {
                final url = Uri.parse('https://livepix.gg/postolegal');
                try {
                  await launchUrl(url, mode: LaunchMode.externalApplication);
                } catch (_) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Não foi possível abrir o link.')),
                  );
                }
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> loginComGoogle() async {
    final googleUser = await GoogleSignIn().signIn();
    if (googleUser == null) return;

    final googleAuth = await googleUser.authentication;

    final credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );

    await FirebaseAuth.instance.signInWithCredential(credential);
    setState(() {});
  }

  void abrirFormularioPosto(BuildContext context, {gmaps.LatLng? posicaoInicial}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => FormularioPosto(posicaoInicial: posicaoInicial),
    );
  }

  void abrirFormularioSugestao(BuildContext context, {gmaps.LatLng? posicaoInicial}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => FormularioSugestao(posicaoInicial: posicaoInicial),
    );
  }

  Future<void> _inicializarLocalizacaoAutomatica() async {
    await Future.delayed(const Duration(milliseconds: 500));
    if (_mapController != null) {
      await _centralizarNoUsuario(mostrarSnackbarErro: false);
    }
  }

  Future<void> _centralizarNoUsuario({bool mostrarSnackbarErro = true}) async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (mostrarSnackbarErro) _mostrarSnackbar('Permissão de localização negada');
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      if (mostrarSnackbarErro) _mostrarSnackbar('Permissão negada permanentemente. Ative nas configurações.');
      return;
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      
      final userLatLng = gmaps.LatLng(position.latitude, position.longitude);

      _mapController?.animateCamera(gmaps.CameraUpdate.newLatLng(userLatLng));

      setState(() {
        _userLocationMarker = gmaps.Marker(
          markerId: const gmaps.MarkerId('user_location'),
          position: userLatLng,
          icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
            gmaps.BitmapDescriptor.hueGreen,
          ),
          infoWindow: const gmaps.InfoWindow(title: '📍 Você está aqui'),
        );
      });
    } catch (e) {
      if (mostrarSnackbarErro) _mostrarSnackbar('Não foi possível obter localização.');
    }
  }

  void _mostrarSnackbar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final isAdmin = user != null && admins.contains(user.email);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Postos Autuados'),
        actions: [
          if (user == null)
            IconButton(
              icon: const Icon(Icons.login),
              onPressed: loginComGoogle,
            ),
          if (user != null)
            IconButton(
              icon: const Icon(Icons.logout),
              onPressed: () async {
                await GoogleSignIn().signOut();
                await FirebaseAuth.instance.signOut();
                setState(() {});
              },
            ),
          if (isAdmin)
            IconButton(
              icon: const Icon(Icons.assignment),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ModeracaoScreen()),
                );
              },
            ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('postos')
            .where('aprovado', isEqualTo: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;

          final markers = docs.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            if (data['location'] == null) return null;

            final geo = data['location'] as GeoPoint;

            return gmaps.Marker(
              markerId: gmaps.MarkerId(doc.id),
              position: gmaps.LatLng(geo.latitude, geo.longitude),
              onTap: () => _mostrarDetalhesPosto(context, doc.id, data, isAdmin),
            );
          }).whereType<gmaps.Marker>().toSet();

          if (_userLocationMarker != null) {
            markers.add(_userLocationMarker!);
          }

          return Stack(
            children: [
              gmaps.GoogleMap(
                initialCameraPosition: const gmaps.CameraPosition(
                  target: gmaps.LatLng(-22.9068, -43.1729),
                  zoom: 12,
                ),
                markers: markers,
                onMapCreated: (controller) {
                  _mapController = controller;
                },
                onLongPress: isAdmin
                    ? (posicao) => abrirFormularioPosto(context, posicaoInicial: posicao)
                    : (posicao) => abrirFormularioSugestao(context, posicaoInicial: posicao),
                myLocationEnabled: true,
                myLocationButtonEnabled: false,
              ),
              Positioned(
                bottom: 80,
                right: 16,
                child: FloatingActionButton(
                  heroTag: 'location',
                  mini: true,
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  onPressed: _centralizarNoUsuario,
                  child: const Icon(Icons.my_location),
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton(
              onPressed: () => abrirFormularioPosto(context),
              child: const Icon(Icons.add),
            )
          : FloatingActionButton.extended(
              onPressed: () => abrirFormularioSugestao(context),
              label: const Text('Sugerir Posto'),
              icon: const Icon(Icons.add_location_alt),
            ),
    );
  }

  void _mostrarDetalhesPosto(BuildContext context, String docId, Map<String, dynamic> data, bool isAdmin) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                data['nome'] ?? '',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 10),
              Html(data: data['descricao'] ?? ''),
              const SizedBox(height: 12),
              if ((data['link'] ?? '').isNotEmpty)
                ElevatedButton(
                  onPressed: () async {
                    final uri = Uri.parse(data['link']);
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri);
                    }
                  },
                  child: const Text('Ver no Maps'),
                ),
              const SizedBox(height: 12),
              if (isAdmin)
                Column(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => FormularioPosto(
                              docId: docId,
                              dados: data,
                            ),
                          );
                        },
                        child: const Text('Editar'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                        onPressed: () async {
                          await FirebaseFirestore.instance
                              .collection('postos')
                              .doc(docId)
                              .delete();
                          Navigator.pop(context);
                        },
                        child: const Text('Excluir'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class FormularioPosto extends StatefulWidget {
  final String? docId;
  final Map<String, dynamic>? dados;
  final gmaps.LatLng? posicaoInicial;

  const FormularioPosto({super.key, this.docId, this.dados, this.posicaoInicial});

  @override
  State<FormularioPosto> createState() => _FormularioPostoState();
}

class _FormularioPostoState extends State<FormularioPosto> {
  final nome = TextEditingController();
  final lat = TextEditingController();
  final lng = TextEditingController();
  final link = TextEditingController();
  final descricao = TextEditingController();

  @override
  void initState() {
    super.initState();

    if (widget.posicaoInicial != null) {
      lat.text = widget.posicaoInicial!.latitude.toString();
      lng.text = widget.posicaoInicial!.longitude.toString();
    }

    if (widget.dados != null) {
      final d = widget.dados!;
      nome.text = d['nome'] ?? '';
      descricao.text = d['descricao'] ?? '';
      link.text = d['link'] ?? '';

      if (d['location'] != null) {
        final geo = d['location'] as GeoPoint;
        lat.text = geo.latitude.toString();
        lng.text = geo.longitude.toString();
      }
    }
  }

  void salvar() async {
    final data = {
      'nome': nome.text,
      'location': GeoPoint(
        double.parse(lat.text),
        double.parse(lng.text),
      ),
      'descricao': descricao.text,
      'link': link.text,
      'aprovado': true, // postos cadastrados diretamente pelo admin são aprovados
    };

    if (widget.docId == null) {
      await FirebaseFirestore.instance.collection('postos').add(data);
    } else {
      await FirebaseFirestore.instance
          .collection('postos')
          .doc(widget.docId)
          .update(data);
    }

    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              TextField(
                controller: nome,
                decoration: const InputDecoration(labelText: 'Nome'),
              ),
              TextField(
                controller: lat,
                decoration: const InputDecoration(labelText: 'Latitude'),
              ),
              TextField(
                controller: lng,
                decoration: const InputDecoration(labelText: 'Longitude'),
              ),
              TextField(
                controller: link,
                decoration: const InputDecoration(labelText: 'Link'),
              ),
              TextField(
                controller: descricao,
                decoration: const InputDecoration(labelText: 'Descrição'),
              ),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: salvar, child: const Text('Salvar')),
            ],
          ),
        ),
      ),
    );
  }
}

class FormularioSugestao extends StatefulWidget {
  final gmaps.LatLng? posicaoInicial;

  const FormularioSugestao({super.key, this.posicaoInicial});

  @override
  State<FormularioSugestao> createState() => _FormularioSugestaoState();
}

class _FormularioSugestaoState extends State<FormularioSugestao> {
  final nome = TextEditingController();
  final lat = TextEditingController();
  final lng = TextEditingController();
  final link = TextEditingController();
  final descricao = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.posicaoInicial != null) {
      lat.text = widget.posicaoInicial!.latitude.toString();
      lng.text = widget.posicaoInicial!.longitude.toString();
    }
  }

  void enviarSugestao() async {
    final data = {
      'nome': nome.text,
      'location': GeoPoint(
        double.parse(lat.text),
        double.parse(lng.text),
      ),
      'descricao': descricao.text,
      'link': link.text,
      'status': 'pendente',
      'data_criacao': FieldValue.serverTimestamp(),
    };

    await FirebaseFirestore.instance.collection('sugestoes').add(data);

    Navigator.pop(context);
    _mostrarSnackbar('Sugestão enviada para moderação. Obrigado!');
  }

  void _mostrarSnackbar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const Text(
                'Sugerir novo posto',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: nome,
                decoration: const InputDecoration(labelText: 'Nome do posto'),
              ),
              TextField(
                controller: lat,
                decoration: const InputDecoration(labelText: 'Latitude'),
              ),
              TextField(
                controller: lng,
                decoration: const InputDecoration(labelText: 'Longitude'),
              ),
              TextField(
                controller: link,
                decoration: const InputDecoration(labelText: 'Link (Google Maps, etc.)'),
              ),
              TextField(
                controller: descricao,
                decoration: const InputDecoration(labelText: 'Descrição'),
                maxLines: 3,
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: enviarSugestao,
                child: const Text('Enviar Sugestão'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ModeracaoScreen extends StatelessWidget {
  const ModeracaoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Moderar Sugestões')),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('sugestoes')
            .where('status', isEqualTo: 'pendente')
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;

          if (docs.isEmpty) {
            return const Center(child: Text('Nenhuma sugestão pendente.'));
          }

          return ListView.builder(
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data() as Map<String, dynamic>;

              return Card(
                margin: const EdgeInsets.all(8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data['nome'] ?? 'Sem nome',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      Text(data['descricao'] ?? ''),
                      const SizedBox(height: 8),
                      if ((data['link'] ?? '').isNotEmpty)
                        Text('Link: ${data['link']}'),
                      const SizedBox(height: 8),
                      if (data['location'] != null)
                        Text('Coord: ${(data['location'] as GeoPoint).latitude}, ${(data['location'] as GeoPoint).longitude}'),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () async {
                              await FirebaseFirestore.instance
                                  .collection('sugestoes')
                                  .doc(doc.id)
                                  .delete();
                            },
                            child: const Text('Rejeitar', style: TextStyle(color: Colors.red)),
                          ),
                          const SizedBox(width: 16),
                          ElevatedButton(
                            onPressed: () async {
                              // Aprovar: mover para postos
                              await FirebaseFirestore.instance.collection('postos').add({
                                'nome': data['nome'],
                                'descricao': data['descricao'],
                                'link': data['link'],
                                'location': data['location'],
                                'aprovado': true,
                              });
                              // Remover sugestão
                              await FirebaseFirestore.instance
                                  .collection('sugestoes')
                                  .doc(doc.id)
                                  .delete();
                            },
                            child: const Text('Aprovar'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
