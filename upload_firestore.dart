import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';

void main() async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  final file = File('postos.json');
  final data = jsonDecode(await file.readAsString());

  for (var item in data) {
    await FirebaseFirestore.instance.collection('postos').add({
      'nome': item['nome'],
      'descricao': item['descricao'],
      'link': '',
      'location': GeoPoint(
        item['location']['latitude'],
        item['location']['longitude'],
      ),
    });
  }

  print('Upload concluído!');
}
