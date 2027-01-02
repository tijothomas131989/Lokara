//! The session with a made-up renderer: order, safety and honesty of status.

// A test that cannot go on should stop loudly.
#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod support;

use lokara_application::ports::*;
use lokara_application::session::*;
use lokara_domain::quality::DeviceQuality;
use std::time::{Duration, Instant};
use support::*;

#[test]
fn loads_shows_and_measures() {
    let (s, log) = session(0);
    s.load(scene("meadow")).unwrap();
    s.attach(surface()).unwrap();
    for i in 1..=60u64 {
        s.tick(i * 16_000_000);
        wait_for("a frame", || s.status().frames == i);
    }
    let st = s.status();
    assert_eq!(st.phase, Phase::Ready);
    assert_eq!(st.scene.as_deref(), Some("meadow"));
    assert!((st.speed.unwrap().average_fps - 62.5).abs() < 0.1);
    drop(s);
    assert_eq!(log.lock().unwrap().last().unwrap(), "detach");
}

#[test]
fn draws_nothing_without_a_scene_or_a_surface() {
    let (s, log) = session(0);
    s.attach(surface()).unwrap();
    s.tick(1);
    s.detach();
    s.load(scene("meadow")).unwrap();
    s.tick(2);
    s.detach();
    assert!(!log.lock().unwrap().iter().any(|l| l == "draw"));
}

#[test]
fn ticks_do_not_pile_up_behind_a_slow_phone() {
    let (s, log) = session(20);
    s.load(scene("meadow")).unwrap();
    s.attach(surface()).unwrap();
    for i in 0..500 {
        s.tick(1000 + i);
    }
    s.detach();
    let drawn = log.lock().unwrap().iter().filter(|l| *l == "draw").count();
    assert!((1..=3).contains(&drawn), "{drawn}");
}

#[test]
fn the_surface_is_released_quickly_during_a_long_picture() {
    let (s, _) = session(10);
    s.load(scene("meadow")).unwrap();
    s.attach(surface()).unwrap();
    std::thread::scope(|scope| {
        let long = scope.spawn(|| s.picture(PictureOrder { samples: 200, ..ORDER }));
        std::thread::sleep(Duration::from_millis(50));
        let start = Instant::now();
        s.detach();
        assert!(start.elapsed() < Duration::from_millis(500), "{:?}", start.elapsed());
        s.load(scene("next")).unwrap(); // a new scene gives the picture up
        assert_eq!(long.join().unwrap(), Err(SessionError::Cancelled));
    });
}

#[test]
fn pictures_have_the_size_asked_for_and_bad_orders_are_refused() {
    let (s, _) = session(0);
    assert!(matches!(s.picture(ORDER), Err(SessionError::BadRequest(_))));
    s.load(scene("meadow")).unwrap();
    assert_eq!(s.picture(ORDER).unwrap().pixels.len(), 32 * 16 * 4);
    for bad in [
        PictureOrder { width: 0, ..ORDER },
        PictureOrder { height: 9000, ..ORDER },
        PictureOrder { samples: 0, ..ORDER },
    ] {
        assert!(matches!(s.picture(bad), Err(SessionError::BadRequest(_))));
    }
}

#[test]
fn a_broken_scene_never_reaches_the_renderer() {
    let (s, log) = session(0);
    let mut broken = scene("broken");
    broken.objects[0].levels[0].parts[0].mesh = 7;
    assert!(matches!(s.load(broken), Err(SessionError::Scene(_))));
    s.detach();
    assert!(!log.lock().unwrap().iter().any(|l| l.starts_with("load")));
}

#[test]
fn every_failure_is_told_and_never_freezes_the_caller() {
    let (s, _) = session(0);
    assert!(matches!(s.load(scene("bad")), Err(SessionError::Render(_))));
    assert_eq!(s.status().phase, Phase::Failed { reason: "no memory".into() });

    for (time, said) in [(999, "graphics lost"), (666, "stopped unexpectedly")] {
        let (s, _) = session(0);
        s.load(scene("meadow")).unwrap();
        s.attach(surface()).unwrap();
        s.tick(time);
        wait_for("the failure", || matches!(s.status().phase, Phase::Failed { .. }));
        let Phase::Failed { reason } = s.status().phase else { unreachable!() };
        assert!(reason.contains(said), "{reason}");
        s.detach(); // must return, although nobody is listening
        wait_for("the end", || s.picture(ORDER) == Err(SessionError::Closed));
    }

    let none = Session::start(|| Err(RenderError("no Vulkan".into())), DeviceQuality::Low).unwrap();
    wait_for("the reason", || none.status().phase == Phase::Failed { reason: "no Vulkan".into() });
}
