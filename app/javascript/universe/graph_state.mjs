export function simulationGraph(payload, cached) {
  const nodes = payload.nodes.map(node => {
    const position = cached?.[node.stable_key];
    if (!Array.isArray(position) || position.length !== 3 || !position.every(Number.isFinite)) return { ...node };
    const [x, y, z] = position;
    return { ...node, x, y, z, fx: x, fy: y, fz: z };
  });
  return { nodes, links: payload.links.map(link => ({ ...link })) };
}

export function relatedView(payload, ids) {
  const members = new Set(ids);
  return {
    nodes: payload.nodes.filter(node => members.has(node.id)),
    links: payload.links.filter(link => members.has(link.source) && members.has(link.target)),
    scan_status: payload.scan_status,
  };
}
