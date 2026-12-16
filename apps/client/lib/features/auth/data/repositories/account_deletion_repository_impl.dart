import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/auth/data/datasources/account_deletion_remote_data_source.dart';
import 'package:sat_east_client/features/auth/domain/entities/account_deletion_status.dart';
import 'package:sat_east_client/features/auth/domain/repositories/account_deletion_repository.dart';

class AccountDeletionRepositoryImpl implements AccountDeletionRepository {
  AccountDeletionRepositoryImpl(this._remote);

  final AccountDeletionRemoteDataSource _remote;

  @override
  Future<Result<AccountDeletionStatus>> status() => _remote.status();

  @override
  Future<Result<DateTime>> request(String password) =>
      _remote.request(password);

  @override
  Future<Result<void>> cancel() => _remote.cancel();
}
