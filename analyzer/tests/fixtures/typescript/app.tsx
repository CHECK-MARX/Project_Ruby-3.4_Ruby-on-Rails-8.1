import Base from "./base";
interface Props extends A { title: string }
type Item = Props;
class App extends Base implements Props {}
function Hello() { return <div/>; }
