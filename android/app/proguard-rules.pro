# Remove debug log calls from the Android side of the release build.
-assumenosideeffects class android.util.Log { public static *** d(...); public static *** v(...); public static *** i(...); }
-repackageclasses ''
-allowaccessmodification
