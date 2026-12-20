import 'package:get_it/get_it.dart';

import 'connectivity_service.dart';
import '../data/local/app_database.dart';
import '../data/remote/users_remote_data_source.dart';
import '../data/repositories/contact_repository_impl.dart';
import '../domain/repositories/contact_repository.dart';
import '../presentation/bloc/contacts_bloc.dart';

final getIt = GetIt.instance;

Future<void> configureDependencies() async {
  if (getIt.isRegistered<AppDatabase>()) return;

  getIt.registerLazySingleton<AppDatabase>(AppDatabase.new);
  getIt.registerLazySingleton<ConnectivityService>(ConnectivityService.new);
  getIt.registerLazySingleton<UsersRemoteDataSource>(UsersRemoteDataSource.new);
  getIt.registerLazySingleton<ContactRepository>(
    () => ContactRepositoryImpl(
      local: getIt<AppDatabase>(),
      remote: getIt<UsersRemoteDataSource>(),
      connectivity: getIt<ConnectivityService>(),
    ),
  );
  getIt.registerFactory<ContactsBloc>(
    () => ContactsBloc(getIt<ContactRepository>()),
  );

  await getIt<AppDatabase>().database;
}
