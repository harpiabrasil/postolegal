import 'dart:convert';
import 'dart:typed_data';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  runApp(const UploadApp());
}

class UploadApp extends StatefulWidget {
  const UploadApp({super.key});

  @override
  State<UploadApp> createState() => _UploadAppState();
}

class _UploadAppState extends State<UploadApp> {
  String status = "Iniciando...";

  @override
  void initState() {
    super.initState();
    upload();
  }

  /// Gera um ID determinístico baseado no nome e coordenadas
  String gerarId(String nome, double lat, double lng) {
    final input = '$nome-$lat-$lng';
    final bytes = utf8.encode(input);
    final digest = md5.convert(bytes);
    return digest.toString();
  }

  Future<void> upload() async {
    try {
      final jsonString = await rootBundle.loadString('assets/data/postos.json');
      final data = jsonDecode(jsonString);

      int novos = 0;
      int atualizados = 0;
      int erros = 0;

      for (var item in data) {
        try {
          final nome = item['nome'] ?? '';
          final lat = item['location']['latitude'];
          final lng = item['location']['longitude'];

          final docId = gerarId(nome, lat, lng);

          final docRef = FirebaseFirestore.instance.collection('postos').doc(docId);
          final docSnapshot = await docRef.get();

          await docRef.set({
            'nome': nome,
            'descricao': item['descricao'] ?? '',
            'link': item['link'] ?? '',
            'location': GeoPoint(lat, lng),
            'aprovado': true,
          }, SetOptions(merge: true)); // merge: true atualiza campos se existir

          if (docSnapshot.exists) {
            atualizados++;
          } else {
            novos++;
          }

          setState(() => status = "Processados: ${novos + atualizados} (novos: $novos, atualizados: $atualizados)");
        } catch (e) {
          erros++;
          setState(() => status = "Erro no item ${novos + atualizados}: $e");
        }
      }

      setState(() => status = "✅ Upload concluído! Novos: $novos, Atualizados: $atualizados, Erros: $erros");
    } catch (e) {
      setState(() => status = "Erro geral: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Center(child: Text(status)),
      ),
    );
  }
}
