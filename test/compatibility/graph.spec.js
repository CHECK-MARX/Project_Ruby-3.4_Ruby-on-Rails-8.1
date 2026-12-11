const { test, expect } = require("@playwright/test");
const { build } = require("esbuild");

test("esbuild bundle renders a Three.js graph in WebGL", async ({ page }) => {
  const bundle = await build({
    stdin: {
      contents: `
        import ForceGraph3D from "3d-force-graph";
        window.graph = new ForceGraph3D(document.querySelector("#graph"))
          .width(320).height(240).showNavInfo(false)
          .graphData({
            nodes: [{ id: "file" }, { id: "symbol" }],
            links: [{ source: "file", target: "symbol" }]
          });
      `,
      resolveDir: process.cwd(),
    },
    bundle: true,
    write: false,
  });

  await page.setContent('<main id="graph"></main>');
  await page.addScriptTag({ content: bundle.outputFiles[0].text });
  await expect(page.locator("#graph canvas")).toBeVisible();
  await expect.poll(() => page.evaluate(() => window.graph.renderer().info.render.calls))
    .toBeGreaterThan(0);
  expect(await page.evaluate(() => window.graph.graphData().links.length)).toBe(1);
});
