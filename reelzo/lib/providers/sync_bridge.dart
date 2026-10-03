/// Tiny bridge so CloudSync merges can bump riverpod lookups without a
/// circular import between main.dart and the providers.
void Function()? datasetBumper;

void bumpDatasetVersion() => datasetBumper?.call();
