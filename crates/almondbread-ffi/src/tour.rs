//! Guided tours for the UI (kb: decisions/controls "Guided tours"; core `tour`): the list of
//! bundled tours, and playback on an `Explorer`. Rust applies each step (view, settings,
//! overlays, the orbit probe and marker) and returns the step with the resulting settings, so
//! the UI mirrors them like after `go_to_place`; the end restores what the start saved. After
//! each call, resume the display link.

use almondbread_render::metal::media_time;

use almondbread_core::tour::Platform;

use crate::explorer::{Explorer, ExplorerSettings};
use crate::{CoreError, invalid};

/// A tour for the tour list.
#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct TourInfo {
    pub id: String,
    pub title: String,
    /// One line.
    pub summary: String,
    /// The places whose detail offers the tour (`place: a, b`; empty if none).
    pub places: Vec<String>,
    /// The place whose thumbnail stands for the tour in the lists (`thumbnail:`, else the
    /// first place, else the whole set).
    pub thumbnail: String,
    /// The UI questions it answers (`topics:`, core `tour::TOPICS`): a small link where the
    /// question comes up starts it (kb: decisions/controls "Finding the tours").
    pub topics: Vec<String>,
    /// The tour its last step offers ("Next tour"; core `tour::next_tour`: `next:` or list
    /// order, missing and hidden ones skipped; "" none).
    pub next: String,
    /// Steps on the platform the list was made for.
    pub steps: u32,
    /// About how long it takes there, whole minutes (core `Tour::minutes`).
    pub minutes: u32,
    /// Not listed with the other tours (header `hidden: yes`, like the walkthrough): the UI
    /// offers it in its own place.
    pub hidden: bool,
}

/// The bundled tours, in list order, hidden ones included (`hidden` says which), as they play
/// on the build's default platform.
#[uniffi::export]
pub fn tours() -> Vec<TourInfo> {
    tours_for(default_platform())
}

/// The bundled tours as they play on `platform` ("mac", "phone", "pad"; anything else the
/// build's default): step counts and lengths differ per platform.
#[uniffi::export]
pub fn tours_on(platform: String) -> Vec<TourInfo> {
    tours_for(Platform::named(&platform).unwrap_or_else(default_platform))
}

fn tours_for(p: Platform) -> Vec<TourInfo> {
    use almondbread_core::tour;
    tour::bundled()
        .into_iter()
        .map(|t| {
            let shown = t.for_platform(p);
            TourInfo {
                steps: shown.steps.len() as u32,
                minutes: shown.minutes(),
                next: tour::next_tour(&t.id).unwrap_or_default(),
                thumbnail: t.thumbnail_place(),
                id: t.id,
                title: t.title,
                summary: t.summary,
                places: t.places,
                topics: t.topics,
                hidden: t.hidden,
            }
        })
        .collect()
}

/// One stroke of a glyph (core `icon::Stroke`), in design points from the glyph's centre, y
/// down.
#[derive(Debug, Clone, PartialEq, uniffi::Enum)]
pub enum GlyphStroke {
    /// A polyline with round caps and joins; `points` is x, y, x, y, ...; `width` across.
    Line { points: Vec<f64>, width: f64 },
    /// A circle outline: centre line at `radius`, `width` across.
    Ring { x: f64, y: f64, radius: f64, width: f64 },
    /// A filled circle.
    Disc { x: f64, y: f64, radius: f64 },
}

/// An icon a tour's text shows inline, `{icon:<id>}` (core `icon::INLINE_ICONS`; kb:
/// decisions/controls "Guided tours"): an SF Symbol (`symbol`), or the cockpit's own glyph
/// (`strokes`, `symbol` empty) to draw in the text's colour.
#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct InlineIconInfo {
    pub id: String,
    /// What a screen reader says for it (what it looks like).
    pub label: String,
    /// SF Symbol name, or "" for a glyph.
    pub symbol: String,
    pub strokes: Vec<GlyphStroke>,
    /// Half the side of the square the strokes fit (points), the same for every glyph, so the
    /// icons keep the cockpit's relative sizes.
    pub half_extent: f64,
}

/// Every inline icon a tour text may use.
#[uniffi::export]
pub fn inline_icons() -> Vec<InlineIconInfo> {
    use almondbread_core::icon::{Glyph, INLINE_ICONS, IconArt, Stroke};
    INLINE_ICONS
        .iter()
        .map(|i| {
            let (symbol, strokes) = match i.art {
                IconArt::Symbol(s) => (s.to_string(), Vec::new()),
                IconArt::Glyph(g) => (
                    String::new(),
                    g.strokes()
                        .into_iter()
                        .map(|s| match s {
                            Stroke::Line { points, half_width } => GlyphStroke::Line {
                                points: points.into_iter().flatten().collect(),
                                width: 2.0 * half_width,
                            },
                            Stroke::Ring { center, radius, width } => GlyphStroke::Ring {
                                x: center[0],
                                y: center[1],
                                radius,
                                width,
                            },
                            Stroke::Disc { center, radius } => GlyphStroke::Disc {
                                x: center[0],
                                y: center[1],
                                radius,
                            },
                        })
                        .collect(),
                ),
            };
            InlineIconInfo {
                id: i.id.to_string(),
                label: i.label.to_string(),
                symbol,
                strokes,
                half_extent: Glyph::HALF_EXTENT,
            }
        })
        .collect()
}

/// The platform a tour plays on by default: the Mac, or a touch screen (a tablet's steps).
fn default_platform() -> Platform {
    if cfg!(target_os = "ios") {
        Platform::Pad
    } else {
        Platform::Mac
    }
}

/// The running tour's step and the settings it shows (or, after the end, the restored ones).
#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct TourStepInfo {
    /// False after the end (the settings are the restored ones).
    pub active: bool,
    pub tour_id: String,
    pub tour_title: String,
    /// 0-based.
    pub index: u32,
    pub count: u32,
    pub title: String,
    /// Markdown.
    pub text: String,
    pub settings: ExplorerSettings,
    /// The look the step shows ("" if the tour sets none: the user's stays).
    pub look: String,
    pub orbit: bool,
    pub orbit_length: u32,
    pub map: bool,
    pub map_levels: u32,
    /// The Julia companion panel.
    pub julia: bool,
    pub cosmic: bool,
    pub pi_meter: bool,
    pub compass: bool,
    /// The UI element the step rings (`highlight:`; "" none).
    pub highlight: String,
    /// "open" or "closed": what the step does with the control center on entering ("" nothing).
    pub control_center: String,
    /// What the step asks the user to try (`goal:` zoom-in, zoom-out, move, turn; "" none);
    /// `Explorer::tour_goal_met` says when it is done.
    pub goal: String,
}

fn info(
    h: &almondbread_render::Host<almondbread_render::metal::MetalBackend>,
    ended: Option<(String, String)>,
) -> TourStepInfo {
    let snap = h.tour_snapshot();
    let (highlight, control_center, goal) = match &h.tour {
        Some(t) => {
            let s = t.step();
            (
                s.highlight.clone().unwrap_or_default(),
                match s.control_center {
                    Some(true) => "open",
                    Some(false) => "closed",
                    None => "",
                }
                .to_string(),
                s.goal.map(|g| g.name().to_string()).unwrap_or_default(),
            )
        }
        None => (String::new(), String::new(), String::new()),
    };
    let (active, tour_id, tour_title, index, count, title, text, look) = match (&h.tour, ended) {
        (Some(t), _) => (
            true,
            t.tour.id.clone(),
            t.tour.title.clone(),
            t.index() as u32,
            t.len() as u32,
            t.step().title.clone(),
            t.step().text.clone(),
            t.look().unwrap_or("").to_string(),
        ),
        (None, Some((id, title))) => (false, id, title, 0, 0, String::new(), String::new(), String::new()),
        (None, None) => (
            false,
            String::new(),
            String::new(),
            0,
            0,
            String::new(),
            String::new(),
            String::new(),
        ),
    };
    TourStepInfo {
        active,
        tour_id,
        tour_title,
        index,
        count,
        title,
        text,
        settings: ExplorerSettings::from(&snap.settings),
        look,
        orbit: snap.overlay.orbit,
        orbit_length: snap.overlay.orbit_length as u32,
        map: snap.overlay.map,
        map_levels: snap.overlay.map_levels as u32,
        julia: snap.overlay.julia,
        cosmic: snap.cosmic,
        pi_meter: snap.pi_meter,
        compass: snap.compass,
        highlight,
        control_center,
        goal,
    }
}

#[uniffi::export]
impl Explorer {
    /// Starts the bundled tour `id` at its first step (other motion stops, like a jump; the
    /// settings and view are saved for the end; the parameter lab is left first).
    pub fn start_tour(&self, id: String) -> Result<TourStepInfo, CoreError> {
        self.start_tour_on(id, String::new())
    }

    /// Starts the bundled tour `id` as it plays on `platform` ("mac", "phone" or "pad"; "" the
    /// build's default): the steps and platform blocks for it (kb: decisions/controls "Guided
    /// tours").
    pub fn start_tour_on(&self, id: String, platform: String) -> Result<TourStepInfo, CoreError> {
        let p = if platform.is_empty() {
            default_platform()
        } else {
            Platform::named(&platform).ok_or_else(|| invalid(format!("unknown platform {platform}")))?
        };
        let tour = almondbread_core::tour::named(&id)
            .ok_or_else(|| invalid(format!("unknown tour {id}")))?
            .for_platform(p);
        self.with_host(|h| {
            h.start_tour(tour, media_time());
            Ok(info(h, None))
        })
    }

    /// Goes to step `index` (0-based, clamped): its view and settings ("Next" and "Back").
    /// None without a running tour.
    pub fn tour_go(&self, index: u32) -> Option<TourStepInfo> {
        self.with_host(|h| h.tour_go(index as usize, media_time()).then(|| info(h, None)))
    }

    /// The running step's goal (`goal:`) is done (false without one; poll it with the stats).
    pub fn tour_goal_met(&self) -> bool {
        self.with_host(|h| h.tour_goal_met())
    }

    /// The running tour's step, None without one.
    pub fn tour_step(&self) -> Option<TourStepInfo> {
        self.with_host(|h| h.tour.is_some().then(|| info(h, None)))
    }

    /// "Finish" on the last step: the saved settings come back (returned, `active` false), the
    /// view stays, in the fractal it shows. None without a running tour.
    pub fn finish_tour(&self) -> Option<TourStepInfo> {
        self.with_host(|h| {
            let ended = h.tour.as_ref().map(|t| (t.tour.id.clone(), t.tour.title.clone()))?;
            h.finish_tour();
            Some(info(h, Some(ended)))
        })
    }

    /// Ends the tour: the saved settings come back (returned, `active` false) and the view
    /// flies back to where the tour started (jumps when the flight would take over ~5 s, or at
    /// once without `fly`: on the way into the parameter lab). None without a running tour.
    pub fn end_tour(&self, fly: bool) -> Option<TourStepInfo> {
        self.with_host(|h| {
            let ended = h.tour.as_ref().map(|t| (t.tour.id.clone(), t.tour.title.clone()))?;
            h.end_tour(fly, media_time());
            Some(info(h, Some(ended)))
        })
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn tours_are_listed() {
        let t = super::tours();
        assert!(
            t.iter()
                .any(|t| t.id == "feigenbaum" && t.steps >= 6 && t.places == ["feigenbaum-point"] && !t.hidden)
        );
        assert!(
            t.iter().any(|t| t.id == "welcome" && t.hidden),
            "the walkthrough is hidden"
        );
        let mac = super::tours_on("mac".into());
        let phone = super::tours_on("phone".into());
        let w = |l: &[super::TourInfo]| l.iter().find(|t| t.id == "welcome").cloned().expect("welcome");
        assert!(w(&mac).steps > 0 && w(&phone).steps > 0);
        assert!(w(&mac).minutes >= 1);
        // The walkthrough's end offers the first listed tour.
        let first = mac.iter().find(|t| !t.hidden).expect("a listed tour");
        assert_eq!(w(&mac).next, first.id);
        assert!(t.iter().any(|t| t.topics.iter().any(|x| x == "period")));
    }

    #[test]
    fn inline_icons_are_glyphs_or_symbols() {
        let icons = super::inline_icons();
        let get = |id: &str| icons.iter().find(|i| i.id == id).cloned().expect(id);
        let wheel = get("cockpit-manual");
        assert!(wheel.symbol.is_empty() && wheel.strokes.len() == 4 && wheel.half_extent > 0.0);
        assert!(matches!(wheel.strokes[0], super::GlyphStroke::Ring { .. }));
        assert_eq!(get("mini-map").symbol, "map");
        assert!(get("mini-map").strokes.is_empty());
        for i in &icons {
            assert!(i.symbol.is_empty() != i.strokes.is_empty(), "{}", i.id);
            assert!(!i.label.is_empty());
            for s in &i.strokes {
                if let super::GlyphStroke::Line { points, .. } = s {
                    assert!(points.len() >= 4 && points.len() % 2 == 0, "{}", i.id);
                }
            }
        }
    }
}
