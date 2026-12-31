/// packages/core — núcleo compartilhado do setes-app (decisão 10).
library;

export 'src/core/config/app_config.dart';
export 'src/error/failure.dart';
export 'src/shared/helpers/catalog_i18n.dart';
export 'src/shared/helpers/json_utils.dart';
export 'src/shared/helpers/jwt_utils.dart';
export 'src/shared/helpers/responsive.dart';
export 'src/shared/http/api_client.dart';
export 'src/shared/http/product_token.dart';
export 'src/shared/http/paged_result.dart';
export 'src/shared/list/list_request.dart';
export 'src/shared/list/list_sort.dart';
export 'src/shared/storage/local_prefs.dart';

export 'src/auth/auth_module.dart';
export 'src/auth/domain/entity/auth_session.dart';
export 'src/auth/domain/entity/session_user.dart';
export 'src/auth/domain/usecase/get_me_usecase.dart';
export 'src/auth/presentation/widget/user_badge.dart';
export 'src/auth/domain/entity/institution_option.dart';
export 'src/auth/domain/repository/auth_repository.dart';
export 'src/auth/domain/usecase/change_password_usecase.dart';
export 'src/auth/domain/usecase/change_my_password_usecase.dart';
export 'src/auth/domain/usecase/request_my_password_code_usecase.dart';
export 'src/auth/domain/usecase/login_usecase.dart';
export 'src/auth/domain/usecase/recovery_password_usecase.dart';
export 'src/auth/domain/usecase/select_institution_usecase.dart';
export 'src/auth/data/model/login_result_model.dart';
export 'src/auth/data/datasource/auth_remote_datasource.dart';
export 'src/auth/data/datasource/session_me_datasource.dart';
export 'src/auth/data/repository/auth_repository_impl.dart';
export 'src/auth/presentation/bloc/auth_bloc.dart';
export 'src/auth/presentation/guard/setes_auth_guard.dart';
export 'src/auth/presentation/page/change_password_page.dart';
export 'src/auth/presentation/page/login_page.dart';
export 'src/auth/presentation/page/my_password_page.dart';
export 'src/auth/presentation/page/recovery_password_page.dart';
export 'src/auth/presentation/page/select_institution_page.dart';
export 'src/auth/presentation/content/profile_label.dart';
export 'src/auth/presentation/content/session_reset.dart';
export 'src/auth/presentation/cubit/my_password_cubit.dart';

export 'src/access/domain/entity/session_access.dart';
export 'src/access/domain/repository/access_repository.dart';
export 'src/access/domain/usecase/get_access_usecase.dart';
export 'src/access/data/datasource/access_remote_datasource.dart';
export 'src/access/data/repository/access_repository_impl.dart';

export 'src/menu/domain/entity/menu_entity.dart';
export 'src/menu/domain/repository/menu_repository.dart';
export 'src/menu/domain/usecase/get_menus_usecase.dart';
export 'src/menu/data/model/menu_model.dart';
export 'src/menu/data/datasource/menu_remote_datasource.dart';
export 'src/menu/data/repository/menu_repository_impl.dart';
export 'src/menu/domain/menu_access.dart';
export 'src/menu/data/repository/access_menu_repository.dart';

export 'src/preference/domain/repository/preference_repository.dart';
export 'src/preference/domain/usecase/get_preferences_usecase.dart';
export 'src/preference/domain/usecase/save_preference_usecase.dart';
export 'src/preference/data/datasource/preference_remote_datasource.dart';
export 'src/preference/data/repository/preference_repository_impl.dart';
export 'src/preference/presentation/locale_sync.dart';
export 'src/preference/presentation/widget/language_selector.dart';

export 'src/theme/setes_theme.dart';
export 'src/theme/setes_contrast.dart';
export 'src/theme/tokens/setes_tokens.dart';
export 'src/theme/domain/entity/institution_theme.dart';
export 'src/theme/domain/repository/theme_repository.dart';
export 'src/theme/domain/usecase/get_theme_usecase.dart';
export 'src/theme/domain/usecase/save_theme_usecase.dart';
export 'src/theme/data/datasource/theme_remote_datasource.dart';
export 'src/theme/data/repository/theme_repository_impl.dart';
export 'src/theme/presentation/cubit/theme_cubit.dart';
export 'src/theme/presentation/page/theme_settings_page.dart';
export 'src/theme/presentation/widget/institution_logo.dart';
