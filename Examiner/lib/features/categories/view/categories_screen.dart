import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/category_model.dart';
import '../../../data/repositories/categories_repository.dart';
import '../../notifications/cubit/notifications_cubit.dart';
import '../../notifications/cubit/notifications_state.dart';
import '../cubit/categories_cubit.dart';
import 'widgets/add_category_sheet.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => CategoriesCubit(
        categoriesRepository: context.read<CategoriesRepository>(),
      )..loadCategories(),
      child: const CategoriesView(),
    );
  }
}

class CategoriesView extends StatelessWidget {
  const CategoriesView({super.key});

  void _showAddCategorySheet(BuildContext context) {
    final cubit = context.read<CategoriesCubit>();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (bottomSheetContext) => BlocProvider.value(
        value: cubit,
        child: const AddCategorySheet(),
      ),
    );
  }

  void _confirmDelete(BuildContext context, CategoryModel category) {
    final cubit = context.read<CategoriesCubit>();
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Category?'),
        content: Text(
          'Are you sure you want to delete "${category.name}"?\n'
          'All exams and questions inside this category will also be permanently deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.regulatoryRed,
            ),
            onPressed: () {
              Navigator.of(dialogContext).pop();
              cubit.deleteCategory(category);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Deleted "${category.name}"')),
              );
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Exam Categories'),
        actions: const [
          _NotificationsBellButton(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddCategorySheet(context),
        icon: const Icon(Icons.add, size: 20),
        label: const Text('New Category'),
      ),
      body: Column(
        children: [
          const _NotificationPermissionBanner(),
          Expanded(
            child: BlocConsumer<CategoriesCubit, CategoriesState>(
        listenWhen: (prev, curr) =>
            prev.actionErrorMessage != curr.actionErrorMessage &&
            curr.actionErrorMessage != null,
        listener: (context, state) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.actionErrorMessage!),
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
          );
        },
        builder: (context, state) {
          switch (state.status) {
            case CategoriesStatus.initial:
            case CategoriesStatus.loading:
              return const Center(child: CircularProgressIndicator());

            case CategoriesStatus.failure:
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: AppTheme.regulatoryRed.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.error_outline,
                          size: 28,
                          color: AppTheme.regulatoryRed,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Failed to load categories',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        state.errorMessage ?? 'An unknown error occurred',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                      ),
                      const SizedBox(height: 20),
                      OutlinedButton.icon(
                        onPressed: () =>
                            context.read<CategoriesCubit>().loadCategories(),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              );

            case CategoriesStatus.success:
              if (state.categories.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: AppTheme.raisedColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppTheme.hairlineColor),
                          ),
                          child: const Icon(
                            Icons.folder_open_outlined,
                            size: 32,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No categories yet',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Create a category to start adding theory exams.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: AppTheme.textSecondary,
                              ),
                        ),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          onPressed: () => _showAddCategorySheet(context),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add Category'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: 0.82,
                ),
                itemCount: state.categories.length,
                itemBuilder: (context, index) {
                  final category = state.categories[index];
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        context.push(
                          '/categories/${category.id}/exams',
                          extra: category,
                        );
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (category.imageBase64.isNotEmpty)
                                  Image.memory(
                                    base64Decode(category.imageBase64),
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      color: AppTheme.raisedColor,
                                      child: const Icon(
                                        Icons.image_not_supported_outlined,
                                        size: 32,
                                        color: AppTheme.textMuted,
                                      ),
                                    ),
                                  )
                                else if (category.imageUrl.isNotEmpty)
                                  Image.network(
                                    category.imageUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      color: AppTheme.raisedColor,
                                      child: const Icon(
                                        Icons.image_not_supported_outlined,
                                        size: 32,
                                        color: AppTheme.textMuted,
                                      ),
                                    ),
                                    loadingBuilder:
                                        (context, child, loadingProgress) {
                                      if (loadingProgress == null) return child;
                                      return Container(
                                        color: AppTheme.raisedColor,
                                        child: const Center(
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      );
                                    },
                                  )
                                else
                                  Container(
                                    color: AppTheme.raisedColor,
                                    child: const Icon(
                                      Icons.directions_car_outlined,
                                      size: 36,
                                      color: AppTheme.textMuted,
                                    ),
                                  ),
                                PositionActionDelete(
                                  onDelete: () =>
                                      _confirmDelete(context, category),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            decoration: const BoxDecoration(
                              color: AppTheme.surfaceColor,
                              border: Border(
                                top: BorderSide(color: AppTheme.hairlineColor),
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14.0,
                              vertical: 12.0,
                            ),
                            child: Text(
                              category.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
          }
        },
      ),
          ),
        ],
      ),
    );
  }
}

class PositionActionDelete extends StatelessWidget {
  final VoidCallback onDelete;

  const PositionActionDelete({
    super.key,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 8,
      right: 8,
      child: Material(
        color: Colors.white.withValues(alpha: 0.92),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: AppTheme.hairlineColor),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onDelete,
          child: const Padding(
            padding: EdgeInsets.all(6.0),
            child: Icon(
              Icons.delete_outline,
              color: AppTheme.regulatoryRed,
              size: 18,
            ),
          ),
        ),
      ),
    );
  }
}

class _NotificationsBellButton extends StatelessWidget {
  const _NotificationsBellButton();

  NotificationsCubit? _maybeReadCubit(BuildContext context) {
    try {
      return context.watch<NotificationsCubit>();
    } catch (_) {
      return null;
    }
  }

  void _openNotificationsSheet(
    BuildContext context,
    NotificationsCubit cubit,
  ) {
    cubit.markAllRead();
    cubit.refreshPermissionStatus();
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) {
        return BlocProvider.value(
          value: cubit,
          child: BlocBuilder<NotificationsCubit, NotificationsState>(
            builder: (context, state) {
              final isGranted =
                  state.permissionStatus == NotificationPermissionStatus.granted;
              final isDenied =
                  state.permissionStatus == NotificationPermissionStatus.denied;

              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Completed Exams',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: () => Navigator.of(sheetContext).pop(),
                        ),
                      ],
                    ),
                    if (isGranted || isDenied) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: (isGranted
                                  ? AppTheme.signalEmerald
                                  : AppTheme.roadwayAmber)
                              .withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: (isGranted
                                    ? AppTheme.signalEmerald
                                    : AppTheme.roadwayAmber)
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isGranted
                                  ? Icons.notifications_active_outlined
                                  : Icons.notifications_off_outlined,
                              size: 18,
                              color: isGranted
                                  ? AppTheme.signalEmerald
                                  : AppTheme.roadwayAmber,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                isGranted
                                    ? 'Notifications enabled • Topic: examiners'
                                    : 'Notifications disabled',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: isGranted
                                      ? AppTheme.signalEmerald
                                      : AppTheme.textPrimary,
                                ),
                              ),
                            ),
                            if (isDenied)
                              TextButton(
                                onPressed: () => cubit.requestPermission(),
                                child: const Text('Enable'),
                              ),
                            TextButton(
                              onPressed: () =>
                                  cubit.openNotificationSettings(),
                              child: const Text('Settings'),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    if (state.history.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Text(
                          'No recent exam completions',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: state.history.length,
                          separatorBuilder: (_, _) => const Divider(
                            height: 1,
                            color: AppTheme.hairlineColor,
                          ),
                          itemBuilder: (context, index) {
                            final item = state.history[index];
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 4,
                              ),
                              leading: const CircleAvatar(
                                backgroundColor: Color(0xFFDBEAFE),
                                child: Icon(
                                  Icons.assignment_turned_in_outlined,
                                  color: AppTheme.primaryColor,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                item.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              subtitle: Text(
                                item.body,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.textSecondary,
                                  fontFeatures: [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              trailing: const Icon(
                                Icons.chevron_right,
                                color: AppTheme.textMuted,
                              ),
                              onTap: () {
                                Navigator.of(sheetContext).pop();
                                cubit.openNotification(item);
                              },
                            );
                          },
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _maybeReadCubit(context);
    if (cubit == null) return const SizedBox.shrink();

    final unreadCount = cubit.state.unreadCount;
    return IconButton(
      tooltip: 'Notifications',
      onPressed: () => _openNotificationsSheet(context, cubit),
      icon: Badge(
        isLabelVisible: unreadCount > 0,
        label: Text('$unreadCount'),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}

class _NotificationPermissionBanner extends StatelessWidget {
  const _NotificationPermissionBanner();

  NotificationsCubit? _maybeReadCubit(BuildContext context) {
    try {
      return context.watch<NotificationsCubit>();
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _maybeReadCubit(context);
    if (cubit == null) return const SizedBox.shrink();

    if (cubit.state.permissionStatus != NotificationPermissionStatus.denied) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.roadwayAmber.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppTheme.roadwayAmber.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.notifications_off_outlined,
            color: AppTheme.roadwayAmber,
            size: 20,
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Notifications are off',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Enable notifications to get alerted when candidates finish.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => cubit.requestPermission(),
            child: const Text('Enable'),
          ),
          TextButton(
            onPressed: () => cubit.openNotificationSettings(),
            child: const Text('Settings'),
          ),
        ],
      ),
    );
  }
}
