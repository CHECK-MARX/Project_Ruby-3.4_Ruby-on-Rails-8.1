use self::model::Point as LocalPoint;

mod model {
    pub struct Point(i32);
    pub enum Direction { Left, Right }
    pub type Count = u32;
    pub trait Measure {
        fn measure(&self) -> i32;
    }
    impl Measure for Point {
        fn measure(&self) -> i32 { self.0 }
    }
}

pub fn run() -> i32 { 1 }
