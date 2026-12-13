# Credential Manager (Google sign-in, InnerLands) loads its Google Play
# services provider by class name: keep it from being renamed or removed.
-if class androidx.credentials.CredentialManager
-keep class androidx.credentials.playservices.** {
  *;
}
