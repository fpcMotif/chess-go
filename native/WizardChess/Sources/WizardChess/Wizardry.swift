import AppKit
import Metal
import OSLog
import RealityKit

nonisolated enum ShaderFunction: String, CaseIterable, Sendable {
  case wizardSurface
  case abyssSurface
}

nonisolated struct WizardSurfaceUniforms: Sendable {
  var dissolve: Float
  var aura: Float

  var simdValue: SIMD4<Float> { [dissolve, aura, 0, 0] }
}

nonisolated struct AbyssUniforms: Sendable {
  var style: AbyssStyle
  var speed: Float

  var simdValue: SIMD4<Float> { [style.shaderScalar, speed, 0, 0] }
}

enum Wizardry {
  static let idleAura: Float = 0.12
  private static let log = Logger(subsystem: "dev.chessgo.wizardchess", category: "shader")

  private static let library: (any MTLLibrary)? = {
    guard let device = MTLCreateSystemDefaultDevice(),
      let lib = try? device.makeDefaultLibrary(bundle: .module)
    else {
      log.error("Metal shader library is unavailable; pieces use plain stone")
      return nil
    }
    return lib
  }()

  private static func shader(_ fn: ShaderFunction) -> CustomMaterial.SurfaceShader? {
    guard let library else { return nil }
    return CustomMaterial.SurfaceShader(named: fn.rawValue, in: library)
  }

  private static let surface = shader(.wizardSurface)
  private static let abyssShader = shader(.abyssSurface)

  static func abyss(
    style: AbyssStyle, speed: Float, dark: UInt32, bright: UInt32
  ) -> any RealityKit.Material {
    guard let abyssShader,
      var m = try? CustomMaterial(surfaceShader: abyssShader, lightingModel: .unlit)
    else {
      return UnlitMaterial(color: NSColor(hex: dark))
    }
    m.baseColor = .init(tint: NSColor(hex: dark))
    m.emissiveColor = .init(color: NSColor(hex: bright))
    m.custom.value = AbyssUniforms(style: style, speed: speed).simdValue
    return m
  }

  static func enchant(_ stone: PhysicallyBasedMaterial, glow: UInt32) -> any RealityKit.Material {
    guard let surface, var m = try? CustomMaterial(from: stone, surfaceShader: surface) else {
      return stone
    }
    m.emissiveColor = .init(color: NSColor(hex: glow))
    m.custom.value = WizardSurfaceUniforms(dissolve: 0, aura: idleAura).simdValue
    return m
  }

  static func set(_ entity: Entity, dissolve: Float, aura: Float) {
    let uniforms = WizardSurfaceUniforms(dissolve: dissolve, aura: aura).simdValue
    if let model = entity as? ModelEntity,
      var m = model.model?.materials.first as? CustomMaterial
    {
      m.custom.value = uniforms
      model.model?.materials = [m]
    }
    for child in entity.children { set(child, dissolve: dissolve, aura: aura) }
  }

  static func paint(_ entity: Entity, _ material: any RealityKit.Material) {
    if let model = entity as? ModelEntity { model.model?.materials = [material] }
    for child in entity.children { paint(child, material) }
  }
}
