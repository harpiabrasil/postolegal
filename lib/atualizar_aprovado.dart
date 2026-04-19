import 'package:flutter/widgets.dart'; // necessário para WidgetsFlutterBinding
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  final firestore = FirebaseFirestore.instance;
  final snapshot = await firestore.collection('postos').get();

  for (var doc in snapshot.docs) {
    await doc.reference.update({'aprovado': true});
    print('Atualizado: ${doc.id}');
  }

  print('✅ Todos os postos agora têm "aprovado: true".');
}
