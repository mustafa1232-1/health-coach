import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/session.dart';

// ---------- user ----------
final meProvider = FutureProvider.autoDispose<Json>((ref) async => await ref.read(apiProvider).get('/me') as Json);

final selectedDateProvider = StateProvider<String>((ref) => today());

final todayProvider = FutureProvider.autoDispose<Json>((ref) async {
  final date = ref.watch(selectedDateProvider);
  return await ref.read(apiProvider).get('/me/today', query: {'date': date}) as Json;
});

final courseProvider = FutureProvider.autoDispose<Json?>((ref) async => (await ref.read(apiProvider).get('/me/course'))['course'] as Json?);

final progressDaysProvider = StateProvider<int>((ref) => 30);
final progressProvider = FutureProvider.autoDispose<Json>((ref) async {
  final days = ref.watch(progressDaysProvider);
  return await ref.read(apiProvider).get('/me/progress', query: {'days': days}) as Json;
});

final labTestsProvider = FutureProvider.autoDispose<List>((ref) async => (await ref.read(apiProvider).get('/me/lab-tests'))['items'] as List);

final photosProvider = FutureProvider.autoDispose<List>((ref) async => (await ref.read(apiProvider).get('/me/photos'))['items'] as List);

// ---------- shared ----------
final notificationsProvider = FutureProvider.autoDispose<Json>((ref) async => await ref.read(apiProvider).get('/me/notifications') as Json);

final unreadChatProvider = FutureProvider.autoDispose<int>((ref) async {
  final s = ref.watch(sessionProvider);
  final r = await ref.read(apiProvider).get(s.isAdmin ? '/admin/chats/unread' : '/chat/unread');
  return (r['unread'] as num).toInt();
});

// ---------- admin ----------
final dashboardProvider = FutureProvider.autoDispose<Json>((ref) async => await ref.read(apiProvider).get('/admin/dashboard') as Json);

final foodsProvider = FutureProvider.autoDispose.family<List, String>((ref, q) async => (await ref.read(apiProvider).get('/admin/foods', query: {'q': q}))['items'] as List);
final exercisesProvider = FutureProvider.autoDispose.family<List, String>((ref, q) async => (await ref.read(apiProvider).get('/admin/exercises', query: {'q': q}))['items'] as List);

final adminUserProvider = FutureProvider.autoDispose.family<Json, String>((ref, id) async => await ref.read(apiProvider).get('/admin/users/$id') as Json);

final pricePlansProvider = FutureProvider.autoDispose<List>((ref) async => (await ref.read(apiProvider).get('/admin/price-plans'))['items'] as List);
