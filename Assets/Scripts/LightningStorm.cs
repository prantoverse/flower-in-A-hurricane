// PatiFX / LightningStorm
// One component drives every lightning strike:
//  - the window light (Directional) and a low side flash (Spot) that throws the rose's shadow,
//    huge and stretching, across the stone wall behind it,
//  - a brief whole-room reveal through the ambient light,
//  - the lamp dipping during the flash, then the room falling back into its amber pool,
//  - the sky and the rain on the glass (global shader float _StormFlash), a random bolt, delayed thunder.
// Put it on an empty GameObject named "Storm". Everything is set in the Inspector.
// Call Strike() from a Timeline Signal to land a strike exactly on a beat.
using UnityEngine;

public class LightningStorm : MonoBehaviour
{
    [Header("Window flash")]
    public Light lightningLight;                 // Directional Light, cold blue-white
    public float peakIntensity = 3f;

    [Header("Rose shadow flash")]
    public Light sideLight;                      // Spot Light, low and close to the rose, aimed at it
    public Transform sweepStart;                 // where the side light starts each strike
    public Transform sweepEnd;                   // where it ends: lower = longer shadow
    public Transform aimTarget;                  // the rose
    public float sidePeakIntensity = 6f;
    public float sweepDuration = 0.35f;

    [Header("Room reveal")]
    public Color ambientBase = new Color32(0x05, 0x04, 0x0A, 0xFF);
    public Color ambientFlash = new Color32(0x3A, 0x4A, 0x7A, 0xFF);

    [Header("Lamp falls back")]
    public Light lampLight;                      // the amber key inside the lantern
    [Range(0f, 1f)] public float lampDip = 0.35f; // how much the lamp drops at the peak of a flash

    [Header("Extras")]
    public GameObject[] bolts;                   // LineRenderer bolts outside, one shown per strike
    public AudioSource thunder;

    [Header("Timing (seconds)")]
    public bool autoStrike = true;
    public float minInterval = 4f;
    public float maxInterval = 11f;
    public float thunderDelayMin = 0.4f;
    public float thunderDelayMax = 1.8f;
    [Range(0f, 1f)] public float secondPulse = 0.6f;   // follow-up flicker 0.12 s after the first

    static readonly int FlashID = Shader.PropertyToID("_StormFlash");
    float nextStrike;
    float t = 99f;
    int boltIndex = -1;
    float lampBase;

    void Start()
    {
        if (bolts != null) foreach (var b in bolts) if (b) b.SetActive(false);
        if (lampLight) lampBase = lampLight.intensity;
        Schedule();
        Apply(0f);
    }

    void OnDisable()
    {
        Shader.SetGlobalFloat(FlashID, 0f);
        RenderSettings.ambientLight = ambientBase;
        if (lampLight) lampLight.intensity = lampBase;
    }

    void Schedule() => nextStrike = Time.time + Random.Range(minInterval, maxInterval);

    void Update()
    {
        if (autoStrike && Time.time >= nextStrike) Strike();

        t += Time.deltaTime;
        float e = Mathf.Exp(-t * 14f) + (t > 0.12f ? secondPulse * Mathf.Exp(-(t - 0.12f) * 10f) : 0f);
        Apply(e);

        if (sideLight && sweepStart && sweepEnd)
        {
            float s = Mathf.SmoothStep(0f, 1f, Mathf.Clamp01(t / sweepDuration));
            sideLight.transform.position = Vector3.Lerp(sweepStart.position, sweepEnd.position, s);
            if (aimTarget) sideLight.transform.LookAt(aimTarget);
        }

        if (boltIndex >= 0 && t > 0.25f)
        {
            bolts[boltIndex].SetActive(false);
            boltIndex = -1;
        }
    }

    [ContextMenu("Strike Now")]
    public void Strike()
    {
        t = 0f;
        Schedule();
        if (bolts != null && bolts.Length > 0)
        {
            if (boltIndex >= 0) bolts[boltIndex].SetActive(false);
            boltIndex = Random.Range(0, bolts.Length);
            if (bolts[boltIndex]) bolts[boltIndex].SetActive(true);
        }
        if (thunder) thunder.PlayDelayed(Random.Range(thunderDelayMin, thunderDelayMax));
    }

    void Apply(float e)
    {
        e = Mathf.Clamp01(e);
        if (lightningLight) lightningLight.intensity = peakIntensity * e;
        if (sideLight) sideLight.intensity = sidePeakIntensity * e;
        if (lampLight) lampLight.intensity = lampBase * (1f - lampDip * e);
        RenderSettings.ambientLight = Color.Lerp(ambientBase, ambientFlash, e);
        Shader.SetGlobalFloat(FlashID, e);
    }
}
