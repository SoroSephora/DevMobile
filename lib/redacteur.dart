import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';

class Redacteur {
  int? id;
  String nom;
  String prenom;
  String email;

  Redacteur({
    this.id,
    required this.nom,
    required this.prenom,
    required this.email,
  });

  Redacteur.sansId({
    required this.nom,
    required this.prenom,
    required this.email,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nom': nom,
      'prenom': prenom,
      'email': email,
    };
  }

  factory Redacteur.fromMap(Map<String, dynamic> map) {
    return Redacteur(
      id: map['id'] as int?,
      nom: map['nom'] as String,
      prenom: map['prenom'] as String,
      email: map['email'] as String,
    );
  }
}

class DatabaseManager {
  static Database? _database;
  static const String _tableName = 'redacteurs';
  static const String _sharedPrefsKey = 'redacteurs_list';
  static List<Redacteur> _inMemoryRedacteurs = [];

  Future<Database> get database async {
    if (kIsWeb) {
      return Future.error('SQLite is not supported on web');
    }
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final databasePath = await getDatabasesPath();
    final dbPath = path.join(databasePath, 'redacteurs.db');
    debugPrint('Initialisation de la base de données SQLite à : $dbPath');
    return openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) {
        debugPrint('Création de la table $_tableName');
        return db.execute(
          '''
          CREATE TABLE $_tableName(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nom TEXT,
            prenom TEXT,
            email TEXT
          )
          ''',
        );
      },
    );
  }

  Future<List<Redacteur>> getAllRedacteurs() async {
    if (kIsWeb) {
      debugPrint('Chargement des rédacteurs depuis SharedPreferences');
      final prefs = await SharedPreferences.getInstance();
      final String? redacteursJson = prefs.getString(_sharedPrefsKey);
      if (redacteursJson != null) {
        final List<dynamic> redacteursList = jsonDecode(redacteursJson) as List<dynamic>;
        _inMemoryRedacteurs = redacteursList.map((e) => Redacteur.fromMap(e as Map<String, dynamic>)).toList();
      } else {
        _inMemoryRedacteurs = [];
      }
      debugPrint('Rédacteurs chargés (web) : ${_inMemoryRedacteurs.length}');
      return _inMemoryRedacteurs;
    }
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(_tableName);
    debugPrint('Rédacteurs chargés (SQLite) : ${maps.length}');
    return List.generate(maps.length, (i) => Redacteur.fromMap(maps[i]));
  }

  Future<void> insertRedacteur(Redacteur redacteur) async {
    if (kIsWeb) {
      debugPrint('Ajout d\'un rédacteur (web)');
      redacteur.id = _inMemoryRedacteurs.isEmpty ? 1 : _inMemoryRedacteurs.last.id! + 1;
      _inMemoryRedacteurs.add(redacteur);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sharedPrefsKey, jsonEncode(_inMemoryRedacteurs.map((r) => r.toMap()).toList()));
      debugPrint('Rédacteurs sauvegardés (web) : ${_inMemoryRedacteurs.length}');
      return;
    }
    final db = await database;
    await db.insert(_tableName, redacteur.toMap());
    debugPrint('Rédacteur inséré dans SQLite');
  }

  Future<void> updateRedacteur(Redacteur redacteur) async {
    if (kIsWeb) {
      debugPrint('Mise à jour du rédacteur ID: ${redacteur.id} (web)');
      final index = _inMemoryRedacteurs.indexWhere((r) => r.id == redacteur.id);
      if (index != -1) {
        _inMemoryRedacteurs[index] = redacteur;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_sharedPrefsKey, jsonEncode(_inMemoryRedacteurs.map((r) => r.toMap()).toList()));
        debugPrint('Rédacteurs sauvegardés après mise à jour (web) : ${_inMemoryRedacteurs.length}');
      }
      return;
    }
    final db = await database;
    await db.update(
      _tableName,
      redacteur.toMap(),
      where: 'id = ?',
      whereArgs: [redacteur.id],
    );
    debugPrint('Rédacteur mis à jour dans SQLite');
  }

  Future<void> deleteRedacteur(int id) async {
    debugPrint('Suppression du rédacteur avec ID: $id');
    if (kIsWeb) {
      debugPrint('Avant suppression, taille de la liste (web) : ${_inMemoryRedacteurs.length}');
      _inMemoryRedacteurs.removeWhere((r) => r.id == id);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sharedPrefsKey, jsonEncode(_inMemoryRedacteurs.map((r) => r.toMap()).toList()));
      debugPrint('Après suppression, taille de la liste (web) : ${_inMemoryRedacteurs.length}');
      return;
    }
    final db = await database;
    await db.delete(
      _tableName,
      where: 'id = ?',
      whereArgs: [id],
    );
    debugPrint('Rédacteur supprimé de SQLite');
  }
}

class RedacteurInterface extends StatefulWidget {
  const RedacteurInterface({super.key});

  @override
  State<RedacteurInterface> createState() => _RedacteurInterfaceState();
}

class _RedacteurInterfaceState extends State<RedacteurInterface> {
  final _nomController = TextEditingController();
  final _prenomController = TextEditingController();
  final _emailController = TextEditingController();
  final _dbManager = DatabaseManager();
  List<Redacteur> _redacteurs = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _chargerRedacteurs();
  }

  void _chargerRedacteurs() async {
    debugPrint('Début du chargement des rédacteurs');
    try {
      final redacteurs = await _dbManager.getAllRedacteurs();
      debugPrint('Rédacteurs chargés : ${redacteurs.length}');
      setState(() {
        _redacteurs = redacteurs;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Erreur lors du chargement : $e');
      setState(() {
        _errorMessage = 'Erreur lors du chargement des rédacteurs : $e';
        _isLoading = false;
      });
    }
  }

  void _ajouterRedacteur() async {
    if (_nomController.text.isEmpty ||
        _prenomController.text.isEmpty ||
        _emailController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Veuillez remplir tous les champs."),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      final nouveauRedacteur = Redacteur.sansId(
        nom: _nomController.text,
        prenom: _prenomController.text,
        email: _emailController.text,
      );
      await _dbManager.insertRedacteur(nouveauRedacteur);
      _nomController.clear();
      _prenomController.clear();
      _emailController.clear();
      _chargerRedacteurs();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Rédacteur ajouté avec succès."),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      debugPrint('Erreur lors de l\'enregistrement : $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Erreur lors de l'enregistrement : $e"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _supprimerRedacteur(Redacteur redacteur) {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text("Confirmer la suppression"),
          content: Text(
              "Êtes-vous sûr de vouloir supprimer ${redacteur.nom} ${redacteur.prenom} ?"),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
              },
              child: const Text("Annuler"),
            ),
            TextButton(
              onPressed: () async {
                try {
                  debugPrint('Tentative de suppression du rédacteur ID: ${redacteur.id}');
                  if (redacteur.id == null) {
                    throw Exception('ID du rédacteur est null');
                  }
                  await _dbManager.deleteRedacteur(redacteur.id!);
                  _chargerRedacteurs();
                  Navigator.of(dialogContext).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Rédacteur supprimé avec succès."),
                      backgroundColor: Colors.green,
                    ),
                  );
                } catch (e) {
                  debugPrint('Erreur lors de la suppression : $e');
                  Navigator.of(dialogContext).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text("Erreur lors de la suppression : $e"),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              child: const Text("Supprimer"),
            ),
          ],
        );
      },
    );
  }

  void _modifierRedacteur(Redacteur redacteur) {
    final nomController = TextEditingController(text: redacteur.nom);
    final prenomController = TextEditingController(text: redacteur.prenom);
    final emailController = TextEditingController(text: redacteur.email);

    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text("Modifier le rédacteur"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nomController,
                decoration: const InputDecoration(labelText: 'Nom'),
              ),
              const SizedBox(height: 8.0),
              TextField(
                controller: prenomController,
                decoration: const InputDecoration(labelText: 'Prénom'),
              ),
              const SizedBox(height: 8.0),
              TextField(
                controller: emailController,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
              },
              child: const Text("Annuler"),
            ),
            TextButton(
              onPressed: () async {
                if (nomController.text.isEmpty ||
                    prenomController.text.isEmpty ||
                    emailController.text.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Veuillez remplir tous les champs."),
                      backgroundColor: Colors.red,
                    ),
                  );
                  return;
                }

                try {
                  if (redacteur.id == null) {
                    throw Exception('ID du rédacteur est null');
                  }
                  final redacteurModifie = Redacteur(
                    id: redacteur.id,
                    nom: nomController.text,
                    prenom: prenomController.text,
                    email: emailController.text,
                  );
                  await _dbManager.updateRedacteur(redacteurModifie);
                  _chargerRedacteurs();
                  Navigator.of(dialogContext).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Rédacteur modifié avec succès."),
                      backgroundColor: Colors.green,
                    ),
                  );
                } catch (e) {
                  debugPrint('Erreur lors de la modification : $e');
                  Navigator.of(dialogContext).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text("Erreur lors de la modification : $e"),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              child: const Text("Enregistrer"),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Gestion des rédacteurs"),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(child: Text(_errorMessage!))
              : Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      TextField(
                        controller: _nomController,
                        decoration: const InputDecoration(labelText: 'Nom'),
                      ),
                      const SizedBox(height: 8.0),
                      TextField(
                        controller: _prenomController,
                        decoration: const InputDecoration(labelText: 'Prénom'),
                      ),
                      const SizedBox(height: 8.0),
                      TextField(
                        controller: _emailController,
                        decoration: const InputDecoration(labelText: 'Email'),
                      ),
                      const SizedBox(height: 16.0),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _ajouterRedacteur,
                          icon: const Icon(Icons.add),
                          label: const Text("Ajouter un Rédacteur"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color.fromARGB(255, 93, 132, 173),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10.0),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20.0),
                      Expanded(
                        child: ListView.builder(
                          itemCount: _redacteurs.length,
                          itemBuilder: (context, index) {
                            final redacteur = _redacteurs[index];
                            return Card(
                              margin: const EdgeInsets.symmetric(vertical: 8.0),
                              child: ListTile(
                                title: Text("${redacteur.nom} ${redacteur.prenom}"),
                                subtitle: Text(redacteur.email),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit, color: Colors.blue),
                                      onPressed: () => _modifierRedacteur(redacteur),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete, color: Colors.red),
                                      onPressed: () => _supprimerRedacteur(redacteur),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}