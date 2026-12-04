# Keep rules for the release build (R8 full mode).
#
# There are deliberately no broad "-keep class com.example.** { *; }" rules here.
# Flutter, ML Kit, Play services, Play Billing, CameraX and the plugins all ship
# their own consumer keep rules inside their AARs, and R8 applies those
# automatically. Blanket keeps on top of them stop R8 from removing and
# optimizing unused code, which made the app bigger and use more memory
# (Play Console flagged this under "Monitor").
#
# Add a narrow rule here only for a class that is reached by reflection and
# breaks in a release build.

# Flutter deferred components reference Play Core, which this app doesn't use.
-dontwarn com.google.android.play.core.splitcompat.SplitCompatApplication
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**

# ML Kit references optional classes that aren't on the classpath.
-dontwarn com.google.mlkit.**
