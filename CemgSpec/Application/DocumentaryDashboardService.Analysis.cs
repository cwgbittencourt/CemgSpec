using System.Text.Json;
using CemgSpec.Domain;
using CemgSpec.Infrastructure.Documents;

namespace CemgSpec.Application;

public sealed partial class DocumentaryDashboardService
{
    private static bool IsAnalysisRecord(Feature feature, CatalogEntry entry) =>
        entry.RelativePath.Replace('\\', '/').Equals(
            Path.Combine(feature.SpecKitRelativeDirectory, "verification", "analysis-findings.json").Replace('\\', '/'),
            StringComparison.OrdinalIgnoreCase);

    private static void ParseAnalysisRecord(
        JsonElement root, Feature feature, CatalogEntry entry, List<RecordedGateState> gates,
        List<DocumentaryOccurrence> occurrences, Freshness freshness)
    {
        var location = new DocumentSourceLocation(entry.DocumentId, entry.RelativePath, 1);
        var revision = ReadText(root, "revision");
        var findings = new List<DocumentaryOccurrence>();
        var ids = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var blockers = new List<string>();
        var valid = ReadText(root, "stage") == "analysis"
            && root.TryGetProperty("schema_version", out var version) && version.GetRawText() == "1"
            && revision is not null;

        if (root.TryGetProperty("findings", out var items) && items.ValueKind == JsonValueKind.Array)
        {
            foreach (var item in items.EnumerateArray())
            {
                var id = ReadText(item, "id");
                var scope = ReadText(item, "scope");
                var evidence = ReadText(item, "evidence");
                var action = ReadText(item, "expected_action");
                var severity = ReadText(item, "severity") switch
                {
                    "CRITICAL" => DocumentaryOccurrenceSeverity.Critical,
                    "HIGH" => DocumentaryOccurrenceSeverity.High,
                    "MEDIUM" => DocumentaryOccurrenceSeverity.Medium,
                    "LOW" => DocumentaryOccurrenceSeverity.Low,
                    _ => (DocumentaryOccurrenceSeverity?)null
                };
                var status = ReadText(item, "status");
                if (id is null || !ids.Add(id) || scope is null || evidence is null || action is null ||
                    severity is null || status is not ("OPEN" or "RESOLVED") ||
                    item.ValueKind != JsonValueKind.Object || !item.TryGetProperty("blocking", out var blocking) ||
                    blocking.ValueKind is not (JsonValueKind.True or JsonValueKind.False) ||
                    (severity == DocumentaryOccurrenceSeverity.Critical && !blocking.GetBoolean()))
                {
                    valid = false;
                    continue;
                }

                var active = blocking.GetBoolean() && status == "OPEN";
                if (active) blockers.Add(id);
                findings.Add(new(
                    Guid.NewGuid(), feature.FeatureId, feature.Title,
                    active ? DocumentaryOccurrenceCategory.RecordedBlocker : DocumentaryOccurrenceCategory.AnalysisFinding,
                    severity.Value, $"Achado {id} · {scope}",
                    $"Revisão {revision}. Evidência: {evidence}. Ação esperada: {action}",
                    location, null, null, active ? "Impedimento" : status == "OPEN" ? "Aberto" : "Resolvido"));
            }
        }
        else
        {
            valid = false;
        }

        var state = blockers.Count > 0 ? "BLOCKED" : "READY";
        valid = valid && ReadText(root, "state") == state &&
            root.TryGetProperty("blockers", out var recorded) && recorded.ValueKind == JsonValueKind.Array &&
            recorded.EnumerateArray().Select(item => item.ValueKind == JsonValueKind.String ? item.GetString() : null)
                .SequenceEqual(blockers);
        occurrences.AddRange(findings);
        if (!valid)
        {
            const string message = "O registro de análise está incompleto ou tem estado e impedimentos inconsistentes.";
            blockers.Add(message);
            occurrences.Add(new(
                Guid.NewGuid(), feature.FeatureId, feature.Title, DocumentaryOccurrenceCategory.RecordedBlocker,
                DocumentaryOccurrenceSeverity.High, "Registro de análise inconsistente", message,
                location, null, null, "Impedimento"));
        }

        gates.Add(new(
            entry.DocumentId, entry.RelativePath, feature.FeatureId, feature.Title,
            "Análise para implementação", valid ? state : "BLOCKED", revision, blockers, false,
            "O estado vale para a revisão registrada. A implementação também exige as demais condições de passagem do preset.",
            freshness));
    }

    private static string? ReadText(JsonElement item, string name) =>
        item.ValueKind == JsonValueKind.Object && item.TryGetProperty(name, out var value) &&
        value.ValueKind == JsonValueKind.String && !string.IsNullOrWhiteSpace(value.GetString())
            ? value.GetString()!.Trim()
            : null;
}
