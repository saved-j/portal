package core

import (
	"fmt"
	"strconv"
	"strings"

	"go.yaml.in/yaml/v3"
)

// Apply the selected native interval after the bulk proxy groups have been
// merged back in. Changing the Dart overlay before the merge misses groups
// retained in the Go-side subscription base.
func applyMergedAutoPingInterval(root *yaml.Node, seconds int) error {
	groups := resolveAlias(mappingValue(root, "proxy-groups"))
	if groups == nil || groups.Kind != yaml.SequenceNode {
		return nil
	}
	usedProviders := map[string]bool{}
	for _, entry := range groups.Content {
		group := resolveAlias(entry)
		if group == nil || group.Kind != yaml.MappingNode {
			continue
		}
		typeNode := resolveAlias(mappingValue(group, "type"))
		if typeNode == nil {
			continue
		}
		switch strings.ToLower(typeNode.Value) {
		case "url-test", "fallback", "load-balance":
		default:
			continue
		}
		setNativePingScalar(group, "interval", strconv.Itoa(seconds), "!!int")
		// A group the subscription declared lazy stays lazy: the owner's period
		// must not make the core sweep every node while the portal is unused.
		use := resolveAlias(mappingValue(group, "use"))
		if use == nil || use.Kind != yaml.SequenceNode {
			continue
		}
		for _, item := range use.Content {
			name := resolveAlias(item)
			if name != nil && name.Kind == yaml.ScalarNode {
				usedProviders[name.Value] = true
			}
		}
	}

	providers := resolveAlias(mappingValue(root, "proxy-providers"))
	if providers == nil || providers.Kind != yaml.MappingNode {
		return nil
	}
	for i := 0; i+1 < len(providers.Content); i += 2 {
		name := providers.Content[i]
		if !usedProviders[name.Value] {
			continue
		}
		provider := resolveAlias(providers.Content[i+1])
		if provider == nil || provider.Kind != yaml.MappingNode {
			return fmt.Errorf("proxy provider %q is not a mapping", name.Value)
		}
		health := resolveAlias(mappingValue(provider, "health-check"))
		if health == nil || isNull(health) {
			health = &yaml.Node{Kind: yaml.MappingNode, Tag: "!!map"}
			setMappingValue(provider, "health-check", health)
		} else if health.Kind != yaml.MappingNode {
			return fmt.Errorf("health-check for provider %q is not a mapping", name.Value)
		}
		url := resolveAlias(mappingValue(health, "url"))
		if url == nil || strings.TrimSpace(url.Value) == "" {
			setNativePingScalar(health, "url", defaultTestURL, "!!str")
		}
		setNativePingScalar(health, "enable", "true", "!!bool")
		setNativePingScalar(health, "interval", strconv.Itoa(seconds), "!!int")
	}
	return nil
}

func setNativePingScalar(mapping *yaml.Node, key, value, tag string) {
	setMappingValue(mapping, key, &yaml.Node{Kind: yaml.ScalarNode, Tag: tag, Value: value})
}
