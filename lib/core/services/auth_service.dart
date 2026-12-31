import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/models/user_model.dart';
import '../utils/validators.dart';
import 'cloud_erase.dart';

class _StaleAlias implements Exception {}

class AuthService {
  static AuthService? _instance;
  static SharedPreferences? _prefs;
  fb.FirebaseAuth get _firebaseAuth => fb.FirebaseAuth.instance;
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  UserModel? _currentUser;
  final GoogleSignIn _googleSignIn = GoogleSignIn();

  static const String _authVersionKey = 'auth_version';
  static const String _currentAuthVersion = '2.0';
  static const String _explicitLogoutKey = 'session_ended';
  bool _explicitLogout = false;

  AuthService._();

  static AuthService getInstance() {
    _instance ??= AuthService._();
    return _instance!;
  }

  Future<void> initialize({required String? firebaseUid}) async {
    _currentUser = null;
    _prefs = await SharedPreferences.getInstance();

    final savedVersion = _prefs!.getString(_authVersionKey);
    if (savedVersion != _currentAuthVersion) {
      await _prefs!.remove('current_user');
      await _prefs!.remove('registered_users');
      await _prefs!.setString(_authVersionKey, _currentAuthVersion);
    }

    _explicitLogout = _prefs!.getBool(_explicitLogoutKey) ?? false;

    if (_explicitLogout || firebaseUid == null || firebaseUid.isEmpty) return;

    _loadCurrentUser();
    if (_currentUser?.id == firebaseUid) return;
    _currentUser = null;
    final match = _getRegisteredUsers()
        .where((user) => user['id'] == firebaseUid)
        .firstOrNull;
    if (match == null) return;
    final restored = UserModel.fromJson(match);
    await _prefs!.setString('current_user', jsonEncode(restored.toJson()));
    _currentUser = restored;
  }

  UserModel? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null;

  CollectionReference get _usernamesRef => _firestore.collection('usernames');
  CollectionReference get _usersRef => _firestore.collection('users');

  void _loadCurrentUser() {
    try {
      final jsonString = _prefs!.getString('current_user');
      if (jsonString != null && jsonString.isNotEmpty) {
        final json = jsonDecode(jsonString) as Map<String, dynamic>;
        _currentUser = UserModel.fromJson(json);
      } else {
        _currentUser = null;
      }
    } catch (e) {
      _currentUser = null;
    }
  }

  static ({String uid, String email})? savedLogin(
    String input,
    List<Map<String, dynamic>> accounts,
  ) {
    final key = input.trim().toLowerCase();
    if (key.isEmpty || key.contains('@')) return null;
    final matches = accounts.where(
      (u) =>
          u['isGoogleAccount'] != true &&
          u['username'] is String &&
          (u['username'] as String).toLowerCase() == key,
    );
    if (matches.length != 1) return null;
    final account = matches.single;
    final id = account['id'];
    final email = account['email'];
    if (id is! String ||
        id.isEmpty ||
        email is! String ||
        !email.contains('@')) {
      return null;
    }
    return (uid: id, email: email);
  }

  final _passwordAttempts = <Duration>[];
  final _clock = Stopwatch()..start();

  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    final input = email.trim().toLowerCase();
    final saved = input.contains('@')
        ? null
        : savedLogin(input, _getRegisteredUsers());
    if (!input.contains('@') && saved == null) {
      throw Exception(
        'Use your account email on this device, or continue with Google.',
      );
    }
    final resolvedEmail = saved?.email ?? input;
    final now = _clock.elapsed;
    _passwordAttempts.removeWhere(
      (at) => now - at >= const Duration(seconds: 30),
    );
    if (_passwordAttempts.length >= 5) {
      throw Exception('Too many attempts. Please try again in 30 seconds.');
    }
    _passwordAttempts.add(now);

    try {
      final userCredential = await _firebaseAuth
          .signInWithEmailAndPassword(email: resolvedEmail, password: password)
          .timeout(const Duration(seconds: 15));
      final fbUser = userCredential.user;
      if (fbUser == null) throw Exception('Firebase sign in failed');
      if (saved != null && saved.uid != fbUser.uid) {
        await _firebaseAuth.signOut();
        throw _StaleAlias();
      }
      _passwordAttempts.clear();
      return await _handleFirebaseLogin(fbUser, resolvedEmail);
    } on _StaleAlias {
      throw Exception('Please sign in with your account email.');
    } on TimeoutException {
      throw Exception(
        'Network timeout. Please check your connection and try again.',
      );
    } on fb.FirebaseAuthException catch (e) {
      throw Exception(_firebaseAuthErrorMessage(e));
    } catch (e) {
      if (e.toString().contains('timeout') ||
          e.toString().contains('Timeout')) {
        throw Exception(
          'Network timeout. Please check your connection and try again.',
        );
      }
      throw Exception('Login failed. Please try again.');
    }
  }

  Future<UserModel> _handleFirebaseLogin(fb.User fbUser, String email) async {
    final users = _getRegisteredUsers();
    int existingIndex = -1;
    for (int i = 0; i < users.length; i++) {
      final storedUid = users[i]['id'] as String? ?? '';
      if (storedUid == fbUser.uid) {
        existingIndex = i;
        break;
      }
    }

    Map<String, dynamic> userData;

    if (existingIndex >= 0) {
      userData = Map<String, dynamic>.from(users[existingIndex]);
      userData['isOnline'] = true;
      userData['lastSeen'] = DateTime.now().toIso8601String();
      userData['email'] = fbUser.email ?? email;
      userData['isGoogleAccount'] = false;
      users[existingIndex] = userData;
      _saveRegisteredUsers(users);
    } else {
      final now = DateTime.now().toIso8601String();
      final profile = await _cloudProfile(fbUser.uid);
      final displayName =
          profile?['displayName'] as String? ??
          fbUser.displayName ??
          email.split('@').first;
      final username =
          profile?['username'] as String? ??
          InputValidators.sanitizeUsername(displayName);
      userData = <String, dynamic>{
        'id': fbUser.uid,
        'email': fbUser.email ?? email,
        'displayName': displayName,
        'username': username,
        'photoUrl': fbUser.photoURL,
        'bio': null,
        'isOnline': true,
        'lastSeen': now,
        'createdAt': now,
        'updatedAt': now,
        'preferences': <String, dynamic>{},
        'statistics': <String, dynamic>{
          'totalTasks': 0,
          'completedTasks': 0,
          'totalNotes': 0,
          'focusMinutes': 0,
        },
        'isGoogleAccount': false,
      };
      users.add(userData);
      _saveRegisteredUsers(users);
      _syncUserToFirestore(userData);
    }

    return _rememberSession(userData);
  }

  Future<Map<String, dynamic>?> _cloudProfile(String uid) async {
    try {
      final snapshot = await _usersRef
          .doc(uid)
          .get()
          .timeout(const Duration(seconds: 5));
      return snapshot.data() as Map<String, dynamic>?;
    } on FirebaseException {
      return null;
    } on TimeoutException {
      return null;
    }
  }

  static String chosenName(Object? saved, String fallback) =>
      saved is String && saved.trim().isNotEmpty && saved != 'User'
      ? saved
      : fallback;

  Future<UserModel> register({
    required String email,
    required String password,
    required String displayName,
    String? username,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final finalUsername = InputValidators.sanitizeUsername(
      (username != null && username.isNotEmpty) ? username : displayName,
    );

    fb.User? fbUser;
    try {
      final userCredential = await _firebaseAuth
          .createUserWithEmailAndPassword(
            email: normalizedEmail,
            password: password,
          )
          .timeout(const Duration(seconds: 15));
      fbUser = userCredential.user;
    } on TimeoutException {
      throw Exception(
        'Network timeout. Please check your connection and try again.',
      );
    } on fb.FirebaseAuthException catch (e) {
      throw Exception(_firebaseAuthErrorMessage(e));
    } catch (e) {
      if (e.toString().contains('timeout') ||
          e.toString().contains('Timeout')) {
        throw Exception(
          'Network timeout. Please check your connection and try again.',
        );
      }
      throw Exception('Registration failed. Please try again.');
    }
    if (fbUser == null) throw Exception('Firebase registration failed');

    final now = DateTime.now().toIso8601String();
    final userData = <String, dynamic>{
      'id': fbUser.uid,
      'email': normalizedEmail,
      'displayName': displayName,
      'username': finalUsername,
      'photoUrl': fbUser.photoURL,
      'bio': null,
      'isOnline': true,
      'lastSeen': now,
      'createdAt': now,
      'updatedAt': now,
      'preferences': <String, dynamic>{},
      'statistics': <String, dynamic>{
        'totalTasks': 0,
        'completedTasks': 0,
        'totalNotes': 0,
        'focusMinutes': 0,
      },
      'isGoogleAccount': false,
    };

    final users = _getRegisteredUsers();
    users.add(userData);
    _saveRegisteredUsers(users);

    final userModel = await _rememberSession(userData);

    unawaited(fbUser.sendEmailVerification().catchError((Object _) {}));
    unawaited(_savePrivateClaim(finalUsername, fbUser.uid));
    _syncUserToFirestore(userData);

    return userModel;
  }

  Future<UserModel> signInWithGoogle() async {
    final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
    if (googleUser == null) {
      throw Exception('Google sign in was cancelled');
    }

    final fb.User? fbUser;
    try {
      final auth = await googleUser.authentication.timeout(
        const Duration(seconds: 20),
      );
      final credential = fb.GoogleAuthProvider.credential(
        accessToken: auth.accessToken,
        idToken: auth.idToken,
      );
      final signedIn = await _firebaseAuth
          .signInWithCredential(credential)
          .timeout(const Duration(seconds: 20));
      fbUser = signedIn.user;
    } on TimeoutException {
      throw Exception(
        'Google sign-in timed out. Check your connection and try again.',
      );
    } on fb.FirebaseAuthException catch (e) {
      if (e.code == 'invalid-credential') {
        throw Exception(
          'Google could not verify your sign-in. Choose your account again.',
        );
      }
      throw Exception(_firebaseAuthErrorMessage(e));
    }
    if (fbUser == null) {
      throw Exception('Google sign-in did not finish. Try again.');
    }

    final email = fbUser.email ?? googleUser.email;
    final displayName =
        fbUser.displayName ?? googleUser.displayName ?? email.split('@').first;
    final photoUrl = fbUser.photoURL ?? googleUser.photoUrl;
    final normalizedEmail = email.toLowerCase();

    final users = _getRegisteredUsers();
    int existingIndex = -1;
    for (int i = 0; i < users.length; i++) {
      final storedUid = users[i]['id'] as String? ?? '';
      if (storedUid == fbUser.uid) {
        existingIndex = i;
        break;
      }
    }

    Map<String, dynamic> userData;

    if (existingIndex >= 0) {
      userData = Map<String, dynamic>.from(users[existingIndex]);
      userData['isOnline'] = true;
      userData['lastSeen'] = DateTime.now().toIso8601String();
      if (photoUrl != null) userData['photoUrl'] = photoUrl;
      userData['displayName'] = chosenName(
        userData['displayName'],
        displayName,
      );
      userData['isGoogleAccount'] = true;
      users[existingIndex] = userData;
      _saveRegisteredUsers(users);
    } else {
      final now = DateTime.now().toIso8601String();
      final profile = await _cloudProfile(fbUser.uid);
      final username =
          profile?['username'] as String? ??
          InputValidators.sanitizeUsername(displayName);
      userData = <String, dynamic>{
        'id': fbUser.uid,
        'email': normalizedEmail,
        'displayName': chosenName(profile?['displayName'], displayName),
        'username': username,
        'photoUrl': photoUrl,
        'bio': null,
        'isOnline': true,
        'lastSeen': now,
        'createdAt': now,
        'updatedAt': now,
        'preferences': <String, dynamic>{},
        'statistics': <String, dynamic>{
          'totalTasks': 0,
          'completedTasks': 0,
          'totalNotes': 0,
          'focusMinutes': 0,
        },
        'isGoogleAccount': true,
      };
      users.add(userData);
      _saveRegisteredUsers(users);
      _syncUserToFirestore(userData);
    }

    return _rememberSession(userData);
  }

  Future<UserModel> _rememberSession(Map<String, dynamic> data) async {
    final user = UserModel.fromJson(data);
    await _prefs!.setString('current_user', jsonEncode(user.toJson()));
    await _prefs!.setBool(_explicitLogoutKey, false);
    _explicitLogout = false;
    _currentUser = user;
    return user;
  }

  Future<void> _syncUserToFirestore(Map<String, dynamic> userData) async {
    final ref = _usersRef.doc(userData['id'] as String);
    try {
      await _firestore.runTransaction((tx) async {
        if (!(await tx.get(ref)).exists) {
          tx.set(ref, Map<String, dynamic>.of(userData)..remove('preferences'));
        }
      });
    } on FirebaseException {
      return;
    }
  }

  void mergeCloudProfile(Map<String, dynamic> cloudData) {
    if (_currentUser == null) return;

    final cloudUpdated =
        DateTime.tryParse(cloudData['updatedAt'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0);
    if (cloudUpdated.isBefore(_currentUser!.updatedAt)) return;

    final merged = _currentUser!.copyWith(
      displayName: chosenName(
        cloudData['displayName'],
        _currentUser!.displayName,
      ),
      username: (cloudData['username'] as String?) ?? _currentUser!.username,
      photoUrl: (cloudData['photoUrl'] as String?) ?? _currentUser!.photoUrl,
      bio: (cloudData['bio'] as String?) ?? _currentUser!.bio,
      statistics:
          (cloudData['statistics'] as Map<String, dynamic>?) ??
          _currentUser!.statistics,
      updatedAt: cloudUpdated,
    );

    _currentUser = merged;
    _prefs!.setString('current_user', jsonEncode(merged.toJson()));

    final users = _getRegisteredUsers();
    final index = users.indexWhere((u) => u['id'] == merged.id);
    if (index >= 0) {
      users[index] = Map<String, dynamic>.from(users[index])
        ..addAll(merged.toJson());
      _saveRegisteredUsers(users);
    }
  }

  Future<void> _savePrivateClaim(String username, String uid) async {
    if (username.isEmpty) return;
    try {
      await _usernamesRef.doc(username).set({
        'uid': uid,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      });
    } on FirebaseException {
      return;
    }
  }

  Future<void> logout() async {
    await _firebaseAuth.signOut();
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    _explicitLogout = true;
    await _prefs!.setBool(_explicitLogoutKey, true);
    _currentUser = null;
    await _prefs!.remove('current_user');
  }

  Future<UserModel> updateProfile({
    String? displayName,
    String? username,
    String? bio,
    String? photoUrl,
  }) async {
    if (_currentUser == null) throw Exception('Not authenticated');

    final previous = _currentUser!;
    final normalized = username?.trim().toLowerCase();
    final updated = _currentUser!.copyWith(
      displayName: displayName,
      username: normalized,
      bio: bio,
      photoUrl: photoUrl,
      updatedAt: DateTime.now(),
    );

    if (normalized != null && normalized != previous.username) {
      if (!RegExp(r'^[a-z0-9._-]{1,64}$').hasMatch(normalized)) {
        throw Exception('Invalid username');
      }
      final next = _usernamesRef.doc(normalized);
      final old = previous.username == null || previous.username!.isEmpty
          ? null
          : _usernamesRef.doc(previous.username);
      await _firestore.runTransaction((tx) async {
        final profile = await tx.get(_usersRef.doc(previous.id));
        final claim = await tx.get(next);
        final prior = old == null ? null : await tx.get(old);
        if (claim.exists && claim.get('uid') != previous.id) {
          throw Exception('Username already taken');
        }
        tx.set(next, {
          'uid': previous.id,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        });
        tx.set(
          _usersRef.doc(previous.id),
          profile.exists
              ? (updated.toJson()
                  ..remove('preferences')
                  ..remove('createdAt'))
              : (updated.toJson()..remove('preferences')),
          SetOptions(merge: true),
        );
        if (prior != null && prior.exists && prior.get('uid') == previous.id) {
          tx.delete(old!);
        }
      });
    } else {
      final ref = _usersRef.doc(updated.id);
      await _firestore
          .runTransaction((tx) async {
            final exists = (await tx.get(ref)).exists;
            final data = updated.toJson()..remove('preferences');
            if (exists) data.remove('createdAt');
            tx.set(ref, data, SetOptions(merge: true));
          })
          .timeout(const Duration(seconds: 15));
    }
    _currentUser = updated;
    await _prefs!.setString('current_user', jsonEncode(updated.toJson()));

    final users = _getRegisteredUsers();
    final index = users.indexWhere((u) => u['id'] == updated.id);
    if (index >= 0) {
      users[index] = Map<String, dynamic>.from(users[index])
        ..addAll(updated.toJson());
      await _saveRegisteredUsers(users);
    }

    return updated;
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (_currentUser == null) throw Exception('Not authenticated');

    final fbUser = _firebaseAuth.currentUser;
    if (fbUser == null || fbUser.email == null) {
      throw Exception('Not authenticated with Firebase');
    }

    final credential = fb.EmailAuthProvider.credential(
      email: fbUser.email!,
      password: currentPassword,
    );
    try {
      await fbUser.reauthenticateWithCredential(credential);
      await fbUser.updatePassword(newPassword);
    } on fb.FirebaseAuthException catch (e) {
      throw Exception(switch (e.code) {
        'wrong-password' ||
        'invalid-credential' => 'Your current password is incorrect.',
        _ => _firebaseAuthErrorMessage(e),
      });
    }
  }

  Future<void> confirmIdentity({String? password}) async {
    final user = _firebaseAuth.currentUser;
    if (user == null || user.uid != _currentUser?.id) {
      throw Exception('Sign out, sign in again and retry.');
    }
    try {
      final fb.AuthCredential credential;
      if (_currentUser!.isGoogleAccount) {
        final google = await _googleSignIn.signIn();
        if (google == null) throw Exception('Account deletion canceled.');
        final auth = await google.authentication.timeout(
          const Duration(seconds: 20),
        );
        credential = fb.GoogleAuthProvider.credential(
          accessToken: auth.accessToken,
          idToken: auth.idToken,
        );
      } else {
        if (password == null || password.isEmpty) {
          throw Exception('Enter your password to delete your account.');
        }
        credential = fb.EmailAuthProvider.credential(
          email: user.email!,
          password: password,
        );
      }
      await user
          .reauthenticateWithCredential(credential)
          .timeout(const Duration(seconds: 20));
      await user.getIdToken(true).timeout(const Duration(seconds: 20));
    } on fb.FirebaseAuthException catch (e) {
      throw Exception(switch (e.code) {
        'user-mismatch' => 'Choose the Google account you use with Nudgr.',
        'wrong-password' || 'invalid-credential' =>
          _currentUser!.isGoogleAccount
              ? 'Google could not verify your account. Try again.'
              : 'That password is incorrect.',
        _ => _firebaseAuthErrorMessage(e),
      });
    } on PlatformException {
      throw Exception('Could not reach Google. Check your connection.');
    } on TimeoutException {
      throw Exception('Network timeout. Nothing was deleted.');
    }
  }

  Future<void> deleteAccount() async {
    final user = _firebaseAuth.currentUser;
    if (user == null || user.uid != _currentUser?.id) {
      throw Exception('Sign out, sign in again and retry.');
    }
    try {
      await eraseCloudAccount(
        _firestore,
        user.uid,
        username: _currentUser!.username,
      );
      await user.delete();
    } on TimeoutException {
      throw Exception(
        'Deletion did not finish. Check your connection and retry.',
      );
    } on FirebaseException {
      throw Exception(
        'Deletion did not finish. Check your connection and retry.',
      );
    }
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    final users = _getRegisteredUsers()
      ..removeWhere((u) => u['id'] == user.uid);
    await _saveRegisteredUsers(users);
    await _prefs!.setBool(_explicitLogoutKey, true);
    _explicitLogout = true;
    _currentUser = null;
    await _prefs!.remove('current_user');
  }

  Duration? _lastReset;
  Future<void> resetPassword({required String email}) async {
    final normalizedEmail = email.trim().toLowerCase();
    final now = _clock.elapsed;
    if (_lastReset != null && now - _lastReset! < const Duration(seconds: 30)) {
      throw Exception('Wait 30 seconds before requesting another email.');
    }
    _lastReset = now;
    try {
      await _firebaseAuth
          .sendPasswordResetEmail(email: normalizedEmail)
          .timeout(const Duration(seconds: 15));
    } on fb.FirebaseAuthException catch (e) {
      if (e.code != 'user-not-found') {
        throw Exception(_firebaseAuthErrorMessage(e));
      }
    } on TimeoutException {
      throw Exception('Network timeout. Please try again.');
    }
  }

  String _firebaseAuthErrorMessage(fb.FirebaseAuthException e) {
    switch (e.code) {
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Invalid email or password';
      case 'email-already-in-use':
        return 'An account with this email already exists';
      case 'weak-password':
        return 'Password is too weak';
      case 'invalid-email':
        return 'Invalid email address';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later';
      case 'network-request-failed':
        return 'Network error. Please check your connection';
      default:
        return 'Authentication failed. Please try again.';
    }
  }

  List<Map<String, dynamic>> _getRegisteredUsers() {
    try {
      final jsonString = _prefs!.getString('registered_users');
      if (jsonString == null || jsonString.isEmpty) return [];
      final decoded = jsonDecode(jsonString);
      if (decoded is List) {
        return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  Future<void> _saveRegisteredUsers(List<Map<String, dynamic>> users) async {
    await _prefs!.setString('registered_users', jsonEncode(users));
  }
}
