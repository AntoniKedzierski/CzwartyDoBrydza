using Azure.Extensions.AspNetCore.Configuration.Secrets;
using Azure.Security.KeyVault.Secrets;

namespace Cdb.Server.Configuration;

// Maps {app}--ConnectionStrings--Default to ConnectionStrings:Default and skips other applications' secrets.
public sealed class AppPrefixKeyVaultSecretManager(string appName) : KeyVaultSecretManager {

    private readonly string _prefix = $"{appName.Replace('_', '-')}--";

    public override bool Load(SecretProperties secret) => secret.Name.StartsWith(_prefix, StringComparison.OrdinalIgnoreCase);

    public override string GetKey(KeyVaultSecret secret) => secret.Name[_prefix.Length..].Replace("--", ConfigurationPath.KeyDelimiter);
}
