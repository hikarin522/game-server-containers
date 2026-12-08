namespace GameServerContainers.Launchers;

internal static class ProtonSettings
{
    public static IReadOnlyList<string> PrepareArguments(ProtonLaunchConfiguration configuration)
    {
        if (configuration.IniArgument is not { } ini)
        {
            return configuration.Arguments!;
        }

        var value = File.Exists(ini.Path) ? ReadValue(ini) : null;
        return configuration.Arguments!.Select(argument =>
            argument.Replace(ini.Placeholder, value ?? ini.DefaultValue, StringComparison.Ordinal)).ToArray();
    }

    private static string? ReadValue(IniArgument ini)
    {
        var inSection = false;
        var section = "[" + ini.Section + "]";
        foreach (var line in File.ReadLines(ini.Path))
        {
            var text = line.Trim();
            if (text.StartsWith('['))
            {
                inSection = text.Equals(section, StringComparison.OrdinalIgnoreCase);
                continue;
            }

            var separator = text.IndexOf('=');
            if (inSection && separator > 0 &&
                text[..separator].Trim().Equals(ini.Key, StringComparison.OrdinalIgnoreCase))
            {
                var value = text[(separator + 1)..].Trim();
                return value.Length == 0 ? null : value;
            }
        }

        return null;
    }
}
