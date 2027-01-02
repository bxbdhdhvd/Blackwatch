import AppKit
import RogueECS

/// Draws living entities that have `Position`. Texture ids resolve in `Assets`.
@MainActor
public final class Renderer {
    public init() {}

    public func draw(
        world: World,
        camera: Entity,
        assets: Assets,
        bounds: NSRect,
        fps: Float,
        hint: String
    ) {
        NSColor(calibratedRed: 0.08, green: 0.10, blue: 0.14, alpha: 1).setFill()
        bounds.fill()

        let cameraPosition = world.get(Position.self, from: camera) ?? Position()
        let zoom = CGFloat(world.get(Camera.self, from: camera)?.zoom ?? 48)
        let origin = NSPoint(x: bounds.midX, y: bounds.midY)

        drawGrid(camera: cameraPosition, zoom: zoom, origin: origin, bounds: bounds)

        world.forEachEntity { entity in
            guard let position = world.get(Position.self, from: entity) else { return }
            if world.has(Camera.self, on: entity) { return }

            let screen = NSPoint(
                x: origin.x + CGFloat(position.x - cameraPosition.x) * zoom,
                y: origin.y + CGFloat(position.y - cameraPosition.y) * zoom
            )

            if let sprite = world.get(Sprite.self, from: entity),
               let texture = assets.texture(id: sprite.textureId) {
                let width = CGFloat(sprite.width) * zoom
                let height = CGFloat(sprite.height) * zoom
                let rect = NSRect(
                    x: screen.x - width / 2,
                    y: screen.y - height / 2,
                    width: width,
                    height: height
                )
                texture.color.setFill()
                rect.fill()
                NSColor.white.withAlphaComponent(0.35).setStroke()
                NSBezierPath(rect: rect).stroke()
            } else {
                let size: CGFloat = 10
                let rect = NSRect(x: screen.x - size / 2, y: screen.y - size / 2, width: size, height: size)
                NSColor.systemGray.setFill()
                rect.fill()
            }

            if let health = world.get(Health.self, from: entity) {
                let barWidth: CGFloat = max(24, zoom * 0.7)
                let barHeight: CGFloat = 4
                let ratio = CGFloat(max(0, min(1, health.current / max(health.maximum, 0.001))))
                let bar = NSRect(
                    x: screen.x - barWidth / 2,
                    y: screen.y + zoom * 0.45,
                    width: barWidth,
                    height: barHeight
                )
                NSColor.black.withAlphaComponent(0.55).setFill()
                bar.fill()
                NSColor.systemGreen.setFill()
                NSRect(x: bar.minX, y: bar.minY, width: bar.width * ratio, height: bar.height).fill()
            }

            let label = entity.name as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .medium),
                .foregroundColor: NSColor.white.withAlphaComponent(0.9),
            ]
            let size = label.size(withAttributes: attrs)
            label.draw(
                at: NSPoint(x: screen.x - size.width / 2, y: screen.y - zoom * 0.55 - size.height),
                withAttributes: attrs
            )
        }

        drawHUD(world: world, camera: cameraPosition, fps: fps, hint: hint, bounds: bounds)
    }

    private func drawGrid(camera: Position, zoom: CGFloat, origin: NSPoint, bounds: NSRect) {
        NSColor.white.withAlphaComponent(0.08).setStroke()
        let path = NSBezierPath()
        path.lineWidth = 1

        let left = camera.x - Float(origin.x / zoom) - 1
        let right = camera.x + Float(origin.x / zoom) + 1
        let bottom = camera.y - Float(origin.y / zoom) - 1
        let top = camera.y + Float(origin.y / zoom) + 1

        var x = floor(left)
        while x <= right {
            let sx = origin.x + CGFloat(x - camera.x) * zoom
            path.move(to: NSPoint(x: sx, y: bounds.minY))
            path.line(to: NSPoint(x: sx, y: bounds.maxY))
            x += 1
        }
        var y = floor(bottom)
        while y <= top {
            let sy = origin.y + CGFloat(y - camera.y) * zoom
            path.move(to: NSPoint(x: bounds.minX, y: sy))
            path.line(to: NSPoint(x: bounds.maxX, y: sy))
            y += 1
        }
        path.stroke()

        NSColor.white.withAlphaComponent(0.22).setStroke()
        let axes = NSBezierPath()
        let axisX = origin.x + CGFloat(0 - camera.x) * zoom
        let axisY = origin.y + CGFloat(0 - camera.y) * zoom
        axes.move(to: NSPoint(x: axisX, y: bounds.minY))
        axes.line(to: NSPoint(x: axisX, y: bounds.maxY))
        axes.move(to: NSPoint(x: bounds.minX, y: axisY))
        axes.line(to: NSPoint(x: bounds.maxX, y: axisY))
        axes.stroke()
    }

    private func drawHUD(world: World, camera: Position, fps: Float, hint: String, bounds: NSRect) {
        var playerLine = "player: missing"
        world.forEach(Player.self) { entity, _ in
            if let position = world.get(Position.self, from: entity) {
                playerLine = String(
                    format: "player %@  index=%u  version=%u  pos=(%.2f, %.2f)",
                    entity.name,
                    entity.index,
                    entity.version,
                    position.x,
                    position.y
                )
            }
        }

        let lines = [
            "Blackwatch  ·  rogue ECS live demo",
            String(format: "entities %d    fps %.0f    camera (%.2f, %.2f)", world.entityCount, fps, camera.x, camera.y),
            playerLine,
            hint,
        ]

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
            .foregroundColor: NSColor.white,
        ]
        var y = bounds.maxY - 22
        for line in lines {
            (line as NSString).draw(at: NSPoint(x: 14, y: y), withAttributes: attrs)
            y -= 16
        }
    }
}
