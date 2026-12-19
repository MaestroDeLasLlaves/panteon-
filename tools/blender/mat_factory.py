"""Blender 4.3 PBR material library preserving Godot vehicle material contracts."""
import bpy


def clear_materials():
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)


def _principled(
    name: str,
    color=(0.5, 0.5, 0.5, 1.0),
    metallic=0.0,
    roughness=0.5,
    coat=0.0,
    coat_rough=0.08,
    emission=None,
    emission_strength=0.0,
    alpha=1.0,
    transmission=0.0,
    image=None,
    blend=False,
    specular=None,
) -> bpy.types.Material:
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs and specular is not None:
        bsdf.inputs["Specular IOR Level"].default_value = specular
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = coat_rough
    if "Alpha" in bsdf.inputs:
        bsdf.inputs["Alpha"].default_value = alpha
    if "Transmission Weight" in bsdf.inputs:
        bsdf.inputs["Transmission Weight"].default_value = transmission
    if emission is not None and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (*emission[:3], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    if image is not None:
        tex_node = nt.nodes.new("ShaderNodeTexImage")
        tex_node.image = image
        nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
        if emission is not None and emission_strength > 0.0:
            nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Emission Color"])
    if blend and hasattr(mat, "blend_method"):
        mat.blend_method = "BLEND"
    return mat


def build_vehicle_palette(
    prefix: str,
    body_color=(0.88, 0.89, 0.91, 1.0),
    secondary_color=(0.06, 0.13, 0.28, 1.0),
    stripe_color=(0.0, 0.42, 0.88, 1.0),
    paint_metallic=0.38,
    paint_roughness=0.20,
    plate_img=None,
    battenberg_img=None,
    tire_img=None,
    disc_img=None,
    grille_img=None,
    seat_img=None,
    gauges_img=None,
    mdt_img=None,
    ecg_img=None,
    diamond_img=None,
    rim_color=(0.74, 0.77, 0.81, 1.0),
    caliper_color=(0.75, 0.08, 0.08, 1.0),
) -> dict:
    """Create complete material dictionary with Godot-compatible slot names."""
    mats = {}

    # Runtime tintable car paint slots (no image override -> compatible with TrafficCar & PatrolVehicle)
    for slot in ("MAT_Body", "MAT_Door", "MAT_Hood", "MAT_Trunk"):
        mats[slot] = _principled(
            slot, color=body_color, metallic=paint_metallic, roughness=paint_roughness, coat=0.9, coat_rough=0.06
        )

    # Secondary navy/green/red body zones
    mats["MAT_Body_Sec"] = _principled(
        "MAT_Body_Sec", color=secondary_color, metallic=paint_metallic, roughness=max(paint_roughness, 0.32), coat=0.6, coat_rough=0.14
    )
    mats["MAT_Stripe"] = _principled(
        "MAT_Stripe", color=stripe_color, metallic=0.18, roughness=0.24, coat=0.75, coat_rough=0.08
    )
    mats["MAT_Reflective"] = _principled(
        "MAT_Reflective",
        color=(0.82, 0.92, 0.16, 1.0),
        metallic=0.35,
        roughness=0.18,
        emission=(0.82, 0.92, 0.16),
        emission_strength=0.18,
    )
    if battenberg_img is not None:
        mats["MAT_Battenberg"] = _principled(
            "MAT_Battenberg", metallic=0.25, roughness=0.22, coat=0.7, image=battenberg_img
        )

    # Exterior trim & mechanics
    mats["MAT_Trim"] = _principled("MAT_Trim", color=(0.026, 0.028, 0.031, 1.0), metallic=0.0, roughness=0.82)
    mats["MAT_Door_Trim"] = _principled("MAT_Door_Trim", color=(0.15, 0.15, 0.155, 1.0), metallic=0.05, roughness=0.68)
    mats["MAT_Frame"] = _principled("MAT_Frame", color=(0.010, 0.011, 0.013, 1.0), metallic=0.0, roughness=0.22)
    mats["MAT_Chrome"] = _principled("MAT_Chrome", color=(0.85, 0.88, 0.91, 1.0), metallic=0.96, roughness=0.12)
    mats["MAT_Dark_Chrome"] = _principled("MAT_Dark_Chrome", color=(0.14, 0.15, 0.17, 1.0), metallic=0.9, roughness=0.22)
    mats["MAT_Grille"] = _principled(
        "MAT_Grille", color=(0.07, 0.075, 0.08, 1.0), metallic=0.3, roughness=0.48, image=grille_img
    )
    mats["MAT_Radiator"] = _principled("MAT_Radiator", color=(0.16, 0.17, 0.19, 1.0), metallic=0.85, roughness=0.45)
    mats["MAT_DiamondPlate"] = _principled(
        "MAT_DiamondPlate", color=(0.7, 0.73, 0.76, 1.0), metallic=0.9, roughness=0.28, image=diamond_img
    )

    # Wheels & brakes (low specular matte vulcanized rubber so sky/ELS doesn't tint tires blue)
    mats["MAT_Tire"] = _principled(
        "MAT_Tire", color=(0.025, 0.027, 0.032, 1.0), metallic=0.0, roughness=0.94, image=tire_img, specular=0.10
    )
    mats["MAT_TireSide"] = _principled("MAT_TireSide", color=(0.025, 0.027, 0.032, 1.0), metallic=0.0, roughness=0.94, specular=0.10)
    mats["MAT_Rim"] = _principled("MAT_Rim", color=rim_color, metallic=0.92, roughness=0.20, coat=0.5)
    mats["MAT_Brake_Disc"] = _principled(
        "MAT_Brake_Disc", color=(0.68, 0.70, 0.74, 1.0), metallic=0.92, roughness=0.26, image=disc_img
    )
    mats["MAT_Brake_Caliper"] = _principled(
        "MAT_Brake_Caliper", color=caliper_color, metallic=0.45, roughness=0.30, coat=0.7
    )

    # Glass (transparent cleanly in both Blender & Godot)
    mats["MAT_Glass"] = _principled(
        "MAT_Glass", color=(0.45, 0.62, 0.74, 1.0), metallic=0.05, roughness=0.04, coat=1.0, alpha=0.22, transmission=0.3, blend=True
    )
    mats["MAT_Windshield"] = _principled(
        "MAT_Windshield", color=(0.48, 0.66, 0.78, 1.0), metallic=0.05, roughness=0.04, coat=1.0, alpha=0.20, transmission=0.35, blend=True
    )
    mats["MAT_Glass_Lamp"] = _principled(
        "MAT_Glass_Lamp", color=(0.86, 0.92, 0.98, 1.0), metallic=0.0, roughness=0.03, coat=1.0, alpha=0.28, transmission=0.5, blend=True
    )

    # Independent L/R headlights, DRL, taillights, indicators (damageable individually!)
    mats["MAT_Headlight_L"] = _principled(
        "MAT_Headlight_L", color=(0.96, 0.98, 1.0, 1.0), roughness=0.08, emission=(0.95, 0.97, 1.0), emission_strength=3.5
    )
    mats["MAT_Headlight_R"] = _principled(
        "MAT_Headlight_R", color=(0.96, 0.98, 1.0, 1.0), roughness=0.08, emission=(0.95, 0.97, 1.0), emission_strength=3.5
    )
    mats["MAT_DRL_L"] = _principled(
        "MAT_DRL_L", color=(0.95, 0.98, 1.0, 1.0), roughness=0.08, emission=(0.92, 0.97, 1.0), emission_strength=2.2
    )
    mats["MAT_DRL_R"] = _principled(
        "MAT_DRL_R", color=(0.95, 0.98, 1.0, 1.0), roughness=0.08, emission=(0.92, 0.97, 1.0), emission_strength=2.2
    )
    mats["MAT_Taillight_L"] = _principled(
        "MAT_Taillight_L", color=(0.85, 0.04, 0.04, 1.0), roughness=0.14, emission=(0.92, 0.06, 0.05), emission_strength=2.2
    )
    mats["MAT_Taillight_R"] = _principled(
        "MAT_Taillight_R", color=(0.85, 0.04, 0.04, 1.0), roughness=0.14, emission=(0.92, 0.06, 0.05), emission_strength=2.2
    )
    mats["MAT_Indicator_L"] = _principled(
        "MAT_Indicator_L", color=(0.98, 0.54, 0.02, 1.0), roughness=0.15, emission=(0.98, 0.54, 0.02), emission_strength=0.0
    )
    mats["MAT_Indicator_R"] = _principled(
        "MAT_Indicator_R", color=(0.98, 0.54, 0.02, 1.0), roughness=0.15, emission=(0.98, 0.54, 0.02), emission_strength=0.0
    )

    # Lightbar ELS slots (kept compatible with ELSController.gd)
    mats["PR_LBBase"] = _principled("PR_LBBase", color=(0.08, 0.09, 0.11, 1.0), metallic=0.65, roughness=0.25)
    mats["MAT_LED_Left"] = _principled(
        "MAT_LED_Left", color=(0.08, 0.52, 1.0, 1.0), roughness=0.12, emission=(0.0, 0.53, 1.0), emission_strength=0.25
    )
    mats["MAT_LED_Center"] = _principled(
        "MAT_LED_Center", color=(0.88, 0.94, 1.0, 1.0), roughness=0.12, emission=(0.85, 0.94, 1.0), emission_strength=0.2
    )
    mats["MAT_LED_Right"] = _principled(
        "MAT_LED_Right", color=(0.08, 0.52, 1.0, 1.0), roughness=0.12, emission=(0.0, 0.53, 1.0), emission_strength=0.25
    )

    # Interior cockpit + emergency cabin materials
    mats["MAT_Interior_Floor"] = _principled("MAT_Interior_Floor", color=(0.04, 0.04, 0.042, 1.0), roughness=0.92)
    mats["MAT_Interior_Trim"] = _principled("MAT_Interior_Trim", color=(0.16, 0.16, 0.165, 1.0), roughness=0.66)
    mats["MAT_Dash_Soft"] = _principled("MAT_Dash_Soft", color=(0.055, 0.055, 0.058, 1.0), roughness=0.62)
    mats["MAT_Headliner"] = _principled("MAT_Headliner", color=(0.45, 0.46, 0.48, 1.0), roughness=0.88)
    mats["MAT_Seat_Fabric"] = _principled(
        "MAT_Seat_Fabric", color=(0.10, 0.10, 0.105, 1.0), roughness=0.82, image=seat_img
    )
    mats["MAT_Seat_Accent"] = _principled("MAT_Seat_Accent", color=(0.08, 0.25, 0.62, 1.0), roughness=0.65)
    mats["MAT_Cage_Steel"] = _principled("MAT_Cage_Steel", color=(0.18, 0.20, 0.23, 1.0), metallic=0.85, roughness=0.35)
    mats["MAT_Dash_Gauges"] = _principled(
        "MAT_Dash_Gauges", color=(0.05, 0.12, 0.2, 1.0), roughness=0.15, emission=(0.10, 0.30, 0.65), emission_strength=0.45
    )
    mats["MAT_MDT_Screen"] = _principled(
        "MAT_MDT_Screen", color=(0.05, 0.15, 0.1, 1.0), roughness=0.12, emission=(0.10, 0.45, 0.28), emission_strength=0.45
    )
    mats["MAT_ECG_Screen"] = _principled(
        "MAT_ECG_Screen", color=(0.8, 0.95, 0.85, 1.0), roughness=0.12, emission=(0.6, 0.95, 0.75), emission_strength=1.2, image=ecg_img
    )

    # License plate & signage
    mats["MAT_Plate"] = _principled("MAT_Plate", color=(0.94, 0.95, 0.96, 1.0), roughness=0.25, coat=0.4, image=plate_img)
    mats["MAT_Letter_Light"] = _principled("MAT_Letter_Light", color=(0.96, 0.97, 0.99, 1.0), metallic=0.15, roughness=0.22)
    mats["MAT_Letter_Side"] = _principled("MAT_Letter_Side", color=(0.06, 0.14, 0.34, 1.0), metallic=0.2, roughness=0.24)
    mats["MAT_Red_Flag"] = _principled("MAT_Red_Flag", color=(0.78, 0.08, 0.08, 1.0), roughness=0.35)
    mats["MAT_Yellow_Flag"] = _principled("MAT_Yellow_Flag", color=(0.92, 0.75, 0.06, 1.0), roughness=0.35)

    # Equipment & cargo extras
    mats["MAT_Equip_Red"] = _principled("MAT_Equip_Red", color=(0.76, 0.08, 0.08, 1.0), metallic=0.2, roughness=0.32)
    mats["MAT_Equip_Orange"] = _principled("MAT_Equip_Orange", color=(0.96, 0.38, 0.04, 1.0), roughness=0.36)
    mats["MAT_Equip_MedWhite"] = _principled("MAT_Equip_MedWhite", color=(0.92, 0.93, 0.95, 1.0), roughness=0.38, coat=0.3)
    mats["MAT_Equip_BlueMed"] = _principled("MAT_Equip_BlueMed", color=(0.08, 0.42, 0.78, 1.0), roughness=0.45)

    return mats
